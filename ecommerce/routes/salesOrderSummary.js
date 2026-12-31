const express = require("express");
const { verifyToken, verifyAdmin } = require("../middleware/auth");
const { readFilters, getSummary, exportOrderDetails } = require("../controllers/salesOrderSummaryController");
const router = express.Router();

router.get("/", verifyToken, verifyAdmin, readFilters, getSummary);
router.get("/details.csv", verifyToken, verifyAdmin, readFilters, exportOrderDetails);

module.exports = router;
