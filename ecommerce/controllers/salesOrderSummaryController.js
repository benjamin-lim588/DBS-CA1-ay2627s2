const { getSaleOrderSummary, getSaleOrderDetails } = require("../models/salesOrderSummaryModel");

const parameters = ["startDate", "endDate", "productType", "gender", "status", "ageGroup", "groupBy", "sortBy"];

function readFilters(req, res, next) {
  const filters = {};
  for (const [key, value] of Object.entries(req.query)) {
    if (!parameters.includes(key) || typeof value !== "string") {
      return res.status(400).json({ success: false, message: "Use one value per supported filter." });
    }
    if (value.trim()) filters[key] = value.trim();
  }

  for (const date of [filters.startDate, filters.endDate]) {
    if (date && !/^\d{4}-\d{2}-\d{2}$/.test(date)) {
      return res.status(400).json({ success: false, message: "Use YYYY-MM-DD for order dates." });
    }
  }
  if (filters.gender && !["M", "F"].includes(filters.gender)) {
    return res.status(400).json({ success: false, message: "Choose a gender from the dashboard." });
  }
  if (filters.status && !["COMPLETED", "PACKING", "CANCELLED"].includes(filters.status)) {
    return res.status(400).json({ success: false, message: "Choose a valid order status." });
  }

  res.locals.filters = filters;
  next();
}

async function getSummary(req, res, next) {
  const filters = res.locals.filters;
  try {
    const rows = filters.groupBy === "order_details"
      ? await getSaleOrderDetails(filters)
      : await getSaleOrderSummary(filters);
    // Orders and customers can appear in several groups. Ask SQL for their overall totals.
    const totals = !filters.groupBy || filters.groupBy === "all" ? rows[0] :
      (await getSaleOrderSummary({ ...filters, groupBy: "all", sortBy: "order_date" }))[0];
    res.set("Cache-Control", "no-store").json({ success: true, data: rows, totals });
  } catch (err) {
    next(err);
  }
}

function csvText(value) {
  let text = value ?? "";
  if (/^\s*[=+@-]/.test(text)) text = "'" + text;
  return '"' + text.replace(/"/g, '""') + '"';
}

async function exportOrderDetails(req, res, next) {
  try {
    const rows = await getSaleOrderDetails(res.locals.filters);
    const lines = ["ORDER ID,ORDER DATE,CUSTOMER NAME,GENDER,PRODUCT NAME,CATEGORY,QTY,UNIT PRICE,TOTAL AMOUNT,STATUS"];
    for (const row of rows) {
      lines.push([
        "#" + row.orderId, csvText(row.orderDate), csvText(row.customerName), csvText(row.gender),
        csvText(row.productName), csvText(row.category), row.qty, row.unitPrice, row.totalAmount, csvText(row.status),
      ].join(","));
    }
    res.set("Cache-Control", "no-store").attachment("sales-order-details.csv")
      .type("text/csv").send("\uFEFF" + lines.join("\r\n"));
  } catch (err) {
    next(err);
  }
}

function handleSummaryError(err, req, res, next) {
  if (res.headersSent) return next(err);
  if (err.code === "P0001") {
    return res.status(400).json({ success: false, message: err.message });
  }
  if (err.code === "22007" || err.code === "22008") {
    return res.status(400).json({ success: false, message: "Enter a valid calendar date." });
  }
  console.error("Sales summary request failed", err.code || err.name);
  res.status(500).json({ success: false, message: "Unable to load the sales order summary." });
}

module.exports = { readFilters, getSummary, exportOrderDetails, handleSummaryError };
