const { query } = require("../config/database");

async function createComment(memberId, reviewId, commentText, parentCommentId = null) {
  const result = await query("SELECT public.create_comment($1, $2, $3, $4) AS id",
    [memberId, reviewId, commentText, parentCommentId]);
  return result.rows[0].id;
}

async function getComments(reviewId) {
  const result = await query("SELECT * FROM public.get_comments($1)", [reviewId]);
  return result.rows;
}

async function deleteComment(memberId, commentId) {
  const result = await query("SELECT public.delete_comment($1, $2) AS id", [memberId, commentId]);
  return result.rows[0].id;
}

module.exports = { createComment, getComments, deleteComment };
