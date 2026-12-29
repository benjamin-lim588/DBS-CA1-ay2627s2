const express = require("express");
const commentController = require("../controllers/commentController");
const { verifyToken } = require("../middleware/auth");
const router = express.Router();

router.use(verifyToken);
router.post("/create", commentController.createComment);
router.get("/retrieve/:reviewId", commentController.getComments);
router.delete("/delete", commentController.deleteComment);

module.exports = router;
