startReviewPage(async () => {
  const review = await loadSelectedReview();
  document.getElementById("productName").textContent = review.productName;
  document.getElementById("reviewId").textContent = "Review #" + review.id;
  document.getElementById("rating").value = review.rating;
  document.getElementById("reviewText").value = review.reviewText;
  enableReviewForm(async () => {
    const data = await apiRequest("/api/review/update", "PUT", {
      reviewId: review.id,
      ...readReviewFields(),
    });
    showMessage(data.message, "success");
  });
});
