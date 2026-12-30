const express = require("express");
const { verifyToken, verifyAdmin } = require("../middleware/auth");
const { getSummary } = require("../controllers/salesOrderSummaryController");
const router = express.Router();

router.get("/", verifyToken, verifyAdmin, getSummary);

module.exports = router;
