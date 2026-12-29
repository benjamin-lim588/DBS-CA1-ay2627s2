let allProducts = [];

startReviewPage(async () => {
  const id = new URLSearchParams(window.location.search).get("id");
  if (id !== null) {
    document.getElementById("catalog").hidden = true;
    document.getElementById("productDetail").hidden = false;
    document.getElementById("pageTitle").textContent = "Product details";
    document.getElementById("pageDescription").textContent = "";
    if (!/^[1-9]\d*$/.test(id)) throw new Error("Invalid product ID.");
    await loadProduct(id);
    return;
  }
  try {
    const { products } = await apiRequest("/api/product/retrieve/all");
    allProducts = products;
    filterProducts();
  } catch (err) {
    document.getElementById("productGrid").replaceChildren();
    document.getElementById("productCount").textContent = "Products unavailable";
    throw err;
  }
});

async function loadProduct(id) {
  const { product, reviews } = await apiRequest("/api/product/retrieve/" + encodeURIComponent(id));
  document.title = product.name + " – HydroMax Shop";
  document.getElementById("pageTitle").textContent = product.name;
  document.getElementById("pageDescription").textContent = product.description;
  document.getElementById("productInfo").textContent = [
    product.productType, product.country, formatPrice(product.unitPrice), stockLabel(product.stockQuantity),
  ].filter(Boolean).join(" · ");
  const list = document.getElementById("reviews");
  if (!reviews.length) list.textContent = "No reviews yet.";
  await Promise.all(reviews.map((review) => displayReview(list, review)));
}

function formatPrice(price) {
  return "S$" + Number(price).toFixed(2);
}

function stockLabel(quantity) {
  return Number(quantity) === 0 ? "Out of Stock" : quantity + " in stock";
}

function renderProducts(products) {
  const grid = document.getElementById("productGrid");
  document.getElementById("productCount").textContent =
    `Showing ${products.length} product${products.length !== 1 ? "s" : ""}`;
  grid.replaceChildren();
  if (!products.length) {
    const empty = document.createElement("p");
    empty.className = "no-results";
    empty.textContent = "No products found. Try adjusting your search or filter.";
    grid.append(empty);
    return;
  }
  const template = document.getElementById("productCard");
  for (const product of products) {
    const card = template.content.cloneNode(true);
    card.querySelector(".product-type-badge").textContent = product.productType || "Bottle";
    card.querySelector(".product-name").textContent = product.name;
    card.querySelector(".product-description").textContent = product.description || "No description available.";
    card.querySelector(".product-country").textContent = "🌏 Made in " + (product.country || "N/A");
    card.querySelector(".product-price").textContent = formatPrice(product.unitPrice);
    const stock = card.querySelector(".product-stock");
    stock.textContent = stockLabel(product.stockQuantity);
    if (product.stockQuantity < 20) stock.classList.add(Number(product.stockQuantity) === 0 ? "out" : "low");
    card.querySelector(".view-product").href = "/product/retrieve/?id=" + encodeURIComponent(product.id);
    card.querySelector(".btn-review").addEventListener("click", () => {
      localStorage.setItem("selectedProductId", product.id);
      localStorage.setItem("selectedProductName", product.name);
      window.location.href = "/review/create";
    });
    grid.append(card);
  }
}

function filterProducts() {
  const search = document.getElementById("searchInput").value.toLowerCase();
  const category = document.getElementById("categoryFilter").value;
  const sort = document.getElementById("sortFilter").value;

  const filtered = allProducts.filter((p) => {
    const matchSearch =
      (p.name || "").toLowerCase().includes(search) ||
      (p.description && p.description.toLowerCase().includes(search));
    return matchSearch && (!category || p.productType === category);
  });

  if (sort === "price-asc") filtered.sort((a, b) => a.unitPrice - b.unitPrice);
  else if (sort === "price-desc") filtered.sort((a, b) => b.unitPrice - a.unitPrice);
  else if (sort === "name-asc") filtered.sort((a, b) => (a.name || "").localeCompare(b.name || ""));

  renderProducts(filtered);
}
