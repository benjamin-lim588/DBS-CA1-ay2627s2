const form = document.getElementById("summaryFilters");
const table = document.getElementById("summaryTable");
const exportButton = document.getElementById("exportButton");
const message = document.getElementById("message");
let activeRequest;
const detailColumns = [
  { label: "Order ID", key: "orderId", format: id => "#" + id },
  { label: "Order Date", key: "orderDate" },
  { label: "Customer Name", key: "customerName" },
  { label: "Gender", key: "gender" },
  { label: "Product Name", key: "productName" },
  { label: "Category", key: "category" },
  { label: "Qty", key: "qty" },
  { label: "Unit Price", key: "unitPrice", currency: true, format: twoDecimals },
  { label: "Total Amount", key: "totalAmount", currency: true, format: twoDecimals },
  { label: "Status", key: "status" },
];

const summaryColumns = [
  { label: "Latest Order Date", key: "latestOrderDatetime", format: date => date ? new Date(date).toLocaleDateString("en-SG") : "–" },
  { label: "Total Quantity Sold", key: "totalQuantitySold" },
  { label: "Number of Orders", key: "numberOfOrders" },
  { label: "Number of Customers", key: "numberOfCustomers" },
  { label: "Total Spending", key: "totalSpending", currency: true, format: twoDecimals },
  { label: "Average Order Value", key: "averageOrderValue", currency: true, format: twoDecimals },
];

document.addEventListener("DOMContentLoaded", () => {
  if (!localStorage.getItem("token") || localStorage.getItem("role") !== "1") {
    window.location.replace("/auth/login");
    return;
  }
  document.getElementById("navUsername").textContent = localStorage.getItem("username") || "Admin";
  form.addEventListener("submit", loadSummary);
  form.elements.groupBy.addEventListener("change", updateSortOptions);
  resetFilters();
});

function updateSortOptions() {
  const { groupBy, sortBy } = form.elements;
  for (const option of sortBy.options) {
    option.disabled = groupBy.value !== "order_details" &&
      ["customer_name", "status"].includes(option.value) && option.value !== groupBy.value;
  }
  if (sortBy.selectedOptions[0].disabled) sortBy.value = "order_date";
}

function resetFilters() {
  activeRequest?.abort();
  form.reset();
  updateSortOptions();
  setTableColumns();
  message.className = "message hidden";
  updateStatCards(null);
  showPlaceholder("Use the filters above and click Search to load data.", "No data loaded");
}

async function loadSummary(event) {
  event.preventDefault();
  activeRequest?.abort();
  const request = new AbortController();
  activeRequest = request;
  const params = new URLSearchParams();
  for (const [key, value] of new FormData(form)) {
    if (value) params.set(key, value);
  }
  const columns = setTableColumns();
  message.className = "message hidden";
  updateStatCards(null);
  showPlaceholder("Loading summary…", "Loading…");
  try {
    if (params.has("startDate") && params.has("endDate") && params.get("startDate") > params.get("endDate")) {
      throw new Error("Start date cannot be after end date.");
    }
    const response = await fetch(`/api/admin/dashboard/salesOrderSummary?${params}`, {
      headers: { Authorization: `Bearer ${localStorage.getItem("token")}` },
      signal: request.signal,
    });
    const result = await response.json();
    if (request.signal.aborted) return;
    if (!response.ok || !result.success) {
      throw new Error(result.message || "Unable to load the sales order summary.");
    }
    updateStatCards(result.totals);
    if (!result.data.length || (params.get("groupBy") === "all" && String(result.totals.numberOfOrders) === "0")) {
      showPlaceholder("No orders match these filters.", "0 results");
    } else {
      renderTable(result.data, columns);
    }
  } catch (error) {
    if (request.signal.aborted) return;
    updateStatCards(null);
    showPlaceholder("Check the filters and try Search again.", "No data loaded");
    message.textContent = error instanceof TypeError || error instanceof SyntaxError
      ? "Unable to reach the sales summary service. Please try again." : error.message;
    message.className = "message error";
  }
}

function showPlaceholder(text, count) {
  const body = table.tBodies[0];
  body.replaceChildren();
  const cell = body.insertRow().insertCell();
  cell.colSpan = table.tHead.rows[0].cells.length;
  cell.className = "table-placeholder";
  cell.textContent = text;
  document.getElementById("resultCount").textContent = count;
  exportButton.disabled = true;
}

function twoDecimals(value) {
  return Number(value).toFixed(2);
}

function money(value) {
  return `S$${twoDecimals(value)}`;
}

function setTableColumns() {
  const groupBy = form.elements.groupBy;
  const columns = groupBy.value === "order_details" ? detailColumns : [
    { label: groupBy.value === "all" ? "Group Value" : groupBy.selectedOptions[0].textContent,
      key: "groupValue", format: value => value ?? "Unspecified" },
    ...summaryColumns,
  ];
  const header = table.tHead.rows[0];
  header.replaceChildren();
  for (const column of columns) {
    const th = document.createElement("th");
    th.scope = "col";
    th.textContent = column.label.toUpperCase();
    header.append(th);
  }
  table.dataset.groupBy = groupBy.value;
  return columns;
}

function renderTable(rows, columns) {
  const body = table.tBodies[0];
  body.replaceChildren();
  for (const row of rows) {
    const tr = body.insertRow();
    for (const column of columns) {
      const raw = row[column.key];
      const value = column.format ? column.format(raw) : raw ?? "";
      const cell = tr.insertCell();
      if (column.currency) {
        cell.dataset.csvValue = value;
        cell.textContent = "S$" + value;
      } else {
        cell.textContent = value;
      }
    }
  }
  const unit = columns === detailColumns ? "record" : "group";
  document.getElementById("resultCount").textContent = `${rows.length} ${unit}${rows.length === 1 ? "" : "s"}`;
  exportButton.disabled = rows.length === 0;
}

function updateStatCards(totals) {
  document.getElementById("statTotalOrders").textContent = totals?.numberOfOrders ?? "–";
  document.getElementById("statTotalCustomers").textContent = totals?.numberOfCustomers ?? "–";
  document.getElementById("statTotalRevenue").textContent = totals ? money(totals.totalSpending) : "–";
  document.getElementById("statAvgOrder").textContent = totals ? money(totals.averageOrderValue) : "–";
}

function csvCell(cell) {
  let value = cell.dataset.csvValue ?? cell.textContent;
  if (/^-?\d+(\.\d+)?$/.test(value)) return value;
  if (/^\s*[=+@-]/.test(value)) value = "'" + value;
  return '"' + value.replace(/"/g, '""') + '"';
}

function exportCSV() {
  if (exportButton.disabled) return;
  const lines = Array.from(table.rows, row => Array.from(row.cells, csvCell).join(","));
  const blob = new Blob(["\uFEFF", lines.join("\r\n")], { type: "text/csv;charset=utf-8" });
  downloadCSV(blob, table.dataset.groupBy === "order_details" ? "sales-order-details.csv" : "sales-order-summary.csv");
}

function downloadCSV(blob, filename) {
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = filename;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 1000);
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}
