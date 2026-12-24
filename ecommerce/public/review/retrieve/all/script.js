startReviewPage(async () => {
  const { reviews } = await apiRequest("/api/review/retrieve/all");
  if (!reviews.length) {
    showMessage("You have no reviews yet. Choose Write a Review to get started.");
    return;
  }
  const list = document.getElementById("reviews");
  for (const review of reviews) {
    const card = reviewCard(review);
    const actions = document.createElement("div");
    actions.className = "review-actions";
    for (const label of ["Update", "Delete"]) {
      const link = document.createElement("a");
      link.className = "btn-review";
      link.textContent = label;
      link.href = "/review/" + label.toLowerCase() + "/?id=" + encodeURIComponent(review.id);
      actions.append(link);
    }
    card.append(actions);
    list.append(card);
  }
});
