const express = require("express");
const { verifyToken, verifyAdmin } = require("../middleware/auth");
const { readFilters, getSummary } = require("../controllers/salesOrderSummaryController");
const router = express.Router();

router.get("/", verifyToken, verifyAdmin, readFilters, getSummary);

module.exports = router;
