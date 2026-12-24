startReviewPage(async () => {
  const select = document.getElementById("product");
  const { products } = await apiRequest("/api/product/retrieve/all");
  if (!products.length) {
    showMessage("There are no products available to review.");
    return;
  }
  const selectedId = localStorage.getItem("selectedProductId");
  const selectedName = localStorage.getItem("selectedProductName");
  for (const product of products) {
    const option = new Option(product.name, product.id);
    select.add(option);
    if (String(product.id) === selectedId || (!selectedId && product.name === selectedName)) {
      option.selected = true;
    }
  }
  localStorage.removeItem("selectedProductId");
  localStorage.removeItem("selectedProductName");

  enableReviewForm(async () => {
    const data = await apiRequest("/api/review/create", "POST", {
      productId: Number(select.value),
      ...readReviewFields(),
    });
    document.getElementById("reviewForm").reset();
    showMessage(data.message, "success");
  });
});
