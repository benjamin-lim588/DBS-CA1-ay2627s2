startReviewPage(async () => {
  const review = await loadSelectedReview();
  document.getElementById("productName").textContent = review.productName;
  document.getElementById("reviewId").textContent = "Review #" + review.id;
  document.getElementById("rating").value = review.rating;
  document.getElementById("reviewText").value = review.reviewText;
  function hasChanges() {
    const { rating, reviewText } = readReviewFields();
    return rating !== review.rating || reviewText !== review.reviewText;
  }

  enableReviewForm(async () => {
    const changes = readReviewFields();
    const data = await apiRequest("/api/review/update", "PUT", {
      reviewId: review.id,
      ...changes,
    });
    Object.assign(review, changes);
    showMessage(data.message, "success");
  }, hasChanges);
});
