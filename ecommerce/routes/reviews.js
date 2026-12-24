const express = require("express");
const reviewController = require("../controllers/reviewController");
const { verifyToken } = require("../middleware/auth");
const router = express.Router();

function checkTextType(req, res, next) {
  const { reviewText } = req.body;
  if (reviewText != null && typeof reviewText !== "string") {
    return res.status(400).json({ success: false, message: "Review text must be a string." });
  }
  next();
}

router.post("/create", verifyToken, checkTextType, reviewController.createReview);
router.get("/retrieve/all", verifyToken, reviewController.getReviews);
router.put("/update", verifyToken, checkTextType, reviewController.updateReview);
router.delete("/delete", verifyToken, reviewController.deleteReview);

module.exports = router;
