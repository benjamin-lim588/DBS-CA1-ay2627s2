const commentModel = require("../models/commentModel");

async function createComment(req, res, next) {
  try {
    const { reviewId, commentText, parentCommentId } = req.body;
    if (commentText != null && typeof commentText !== "string") {
      return res.status(400).json({ success: false, message: "Comment text must be a string." });
    }
    const commentId = await commentModel.createComment(req.user.id, reviewId, commentText, parentCommentId);
    res.status(201).json({ success: true, commentId, message: "Comment posted." });
  } catch (err) {
    next(err);
  }
}

async function getComments(req, res, next) {
  try {
    const comments = await commentModel.getComments(req.params.reviewId);
    res.set("Cache-Control", "no-store").json({ success: true, comments });
  } catch (err) {
    next(err);
  }
}

async function deleteComment(req, res, next) {
  try {
    const commentId = await commentModel.deleteComment(req.user.id, req.body.commentId);
    res.json({ success: true, commentId, message: "Comment deleted." });
  } catch (err) {
    next(err);
  }
}

function handleCommentError(err, req, res, next) {
  if (res.headersSent) return next(err);
  if (err.code === "P0001") {
    const status = err.message.endsWith("does not exist.") ? 404 : 400;
    return res.status(status).json({ success: false, message: err.message });
  }
  if (err.code === "22P02" || err.code === "22003") {
    return res.status(400).json({ success: false, message: "IDs must be valid integers." });
  }
  if (err.code === "23503") {
    return res.status(409).json({ success: false, message: "The discussion changed. Reload the page and try again." });
  }
  if (err.status >= 400 && err.status < 500) {
    return res.status(err.status).json({ success: false, message: "Invalid comment request body." });
  }
  console.error("Comment request failed", err.code || err.name);
  res.status(500).json({ success: false, message: "Unable to complete the comment request." });
}

module.exports = { createComment, getComments, deleteComment, handleCommentError };
