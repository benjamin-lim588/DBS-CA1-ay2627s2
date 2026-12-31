const form = document.getElementById("summaryFilters");
const table = document.getElementById("summaryTable");
const exportButton = document.getElementById("exportButton");
const exportDetailsButton = document.getElementById("exportDetailsButton");
const message = document.getElementById("message");
let activeRequest;
let appliedParams;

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
    option.disabled = ["customer_name", "status"].includes(option.value) && option.value !== groupBy.value;
  }
  if (sortBy.selectedOptions[0].disabled) sortBy.value = "order_date";
}

function resetFilters() {
  activeRequest?.abort();
  form.reset();
  updateSortOptions();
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
    if (String(result.totals.numberOfOrders) === "0") {
      showPlaceholder("No orders match these filters.", "0 results");
    } else {
      renderTable(result.data);
      appliedParams = params;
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
  exportDetailsButton.disabled = true;
  appliedParams = null;
}

function money(value) {
  return `S$${Number(value).toFixed(2)}`;
}

function renderTable(rows) {
  const body = table.tBodies[0];
  body.replaceChildren();
  for (const row of rows) {
    const tr = body.insertRow();
    const date = row.latestOrderDatetime ? new Date(row.latestOrderDatetime).toLocaleDateString("en-SG") : "–";
    const values = [row.groupValue ?? "Unspecified", date, row.totalQuantitySold, row.numberOfOrders,
      row.numberOfCustomers, money(row.totalSpending), money(row.averageOrderValue)];
    for (const value of values) tr.insertCell().textContent = value;
  }
  document.getElementById("resultCount").textContent = `${rows.length} group${rows.length === 1 ? "" : "s"}`;
  exportButton.disabled = rows.length === 0;
  exportDetailsButton.disabled = rows.length === 0;
}

function updateStatCards(totals) {
  document.getElementById("statTotalOrders").textContent = totals?.numberOfOrders ?? "–";
  document.getElementById("statTotalCustomers").textContent = totals?.numberOfCustomers ?? "–";
  document.getElementById("statTotalRevenue").textContent = totals ? money(totals.totalSpending) : "–";
  document.getElementById("statAvgOrder").textContent = totals ? money(totals.averageOrderValue) : "–";
}

function exportCSV() {
  if (exportButton.disabled) return;
  const lines = Array.from(table.rows, row => Array.from(row.cells, cell => {
    let value = cell.textContent;
    // Keep names beginning with spreadsheet formula characters as text.
    if (/^\s*[=+@-]/.test(value)) value = "'" + value;
    return '"' + value.replace(/"/g, '""') + '"';
  }).join(","));
  const blob = new Blob(["\uFEFF", lines.join("\r\n")], { type: "text/csv;charset=utf-8" });
  downloadCSV(blob, "sales-order-summary.csv");
}

async function exportOrderDetails() {
  if (exportDetailsButton.disabled || !appliedParams) return;
  const { signal } = activeRequest;
  exportDetailsButton.disabled = true;
  message.className = "message hidden";
  try {
    const response = await fetch(`/api/admin/dashboard/salesOrderSummary/details.csv?${appliedParams}`, {
      headers: { Authorization: `Bearer ${localStorage.getItem("token")}` },
      signal,
    });
    if (!response.ok) {
      const error = await response.json();
      throw new Error(error.message || "Unable to export order details.");
    }
    const blob = await response.blob();
    if (!signal.aborted) downloadCSV(blob, "sales-order-details.csv");
  } catch (error) {
    if (signal.aborted) return;
    message.textContent = error instanceof TypeError || error instanceof SyntaxError
      ? "Unable to reach the order details service. Please try again." : error.message;
    message.className = "message error";
  } finally {
    if (!signal.aborted) exportDetailsButton.disabled = false;
  }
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
