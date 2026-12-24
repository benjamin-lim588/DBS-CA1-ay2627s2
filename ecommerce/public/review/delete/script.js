startReviewPage(async () => {
  const review = await loadSelectedReview();
  document.getElementById("selectedReview").append(reviewCard(review));
  enableReviewForm(async () => {
    if (!window.confirm("Permanently delete this review and its comments?")) return;
    const data = await apiRequest("/api/review/delete", "DELETE", { reviewId: review.id });
    document.getElementById("reviewForm").hidden = true;
    document.getElementById("selectedReview").replaceChildren();
    showMessage(data.message, "success");
  });
});
