const { query } = require("../config/database");

async function getSaleOrderSummary({
  startDate = null, endDate = null, productType = null, gender = null,
  status = null, ageGroup = null, groupBy = "all", sortBy = "order_date",
}) {
  const result = await query(
    "SELECT * FROM public.get_sale_order_summary($1, $2, $3, $4, $5, $6, $7, $8)",
    [startDate, endDate, productType, gender, status, ageGroup, groupBy, sortBy]
  );
  return result.rows;
}

async function getSaleOrderDetails({
  startDate = null, endDate = null, productType = null, gender = null,
  status = null, ageGroup = null, sortBy = "order_date",
}) {
  const result = await query(
    "SELECT * FROM public.get_sale_order_details($1, $2, $3, $4, $5, $6, $7)",
    [startDate, endDate, productType, gender, status, ageGroup, sortBy]
  );
  return result.rows;
}

module.exports = { getSaleOrderSummary, getSaleOrderDetails };
