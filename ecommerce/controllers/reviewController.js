const reviewModel = require("../models/reviewModel");

const createReview = async (req, res, next) => {
  try {
    const { productId, rating, reviewText } = req.body;
    const reviewId = await reviewModel.createReview(req.user.id, productId, rating, reviewText);
    res.status(201).json({ success: true, reviewId, message: "Review created." });
  } catch (err) {
    next(err);
  }
};

const getReviews = async (req, res, next) => {
  try {
    const reviews = await reviewModel.getReviews(req.user.id);
    res.set("Cache-Control", "no-store").json({ success: true, reviews });
  } catch (err) {
    next(err);
  }
};

const updateReview = async (req, res, next) => {
  try {
    const { reviewId, rating, reviewText } = req.body;
    const id = await reviewModel.updateReview(req.user.id, reviewId, rating, reviewText);
    res.json({ success: true, reviewId: id, message: "Review updated." });
  } catch (err) {
    next(err);
  }
};

const deleteReview = async (req, res, next) => {
  try {
    const id = await reviewModel.deleteReview(req.user.id, req.body.reviewId);
    res.json({ success: true, reviewId: id, message: "Review deleted." });
  } catch (err) {
    next(err);
  }
};

const handleReviewError = (err, req, res, next) => {
  if (res.headersSent) return next(err);
  if (err.code === "P0001") {
    const status = err.message.includes("was not found for member") ? 404 : 400;
    return res.status(status).json({ success: false, message: err.message });
  }
  if (err.code === "22P02" || err.code === "22003") {
    return res.status(400).json({ success: false, message: "IDs and ratings must be valid integers." });
  }
  if (err.status >= 400 && err.status < 500) {
    return res.status(err.status).json({ success: false, message: "Invalid review request body." });
  }
  console.error("Review request failed", err.code || err.name);
  res.status(500).json({ success: false, message: "Unable to complete the review request." });
};

module.exports = { createReview, getReviews, updateReview, deleteReview, handleReviewError };
