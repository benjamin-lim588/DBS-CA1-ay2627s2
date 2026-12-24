function showMessage(text, type = "info") {
  const message = document.getElementById("message");
  message.textContent = text;
  message.className = "message " + type;
}

function startReviewPage(load) {
  if (!localStorage.getItem("token")) {
    window.location.replace("/auth/login/");
    return;
  }
  document.getElementById("navUsername").textContent = localStorage.getItem("username") || "User";
  document.getElementById("logout").addEventListener("click", () => {
    localStorage.clear();
    window.location.replace("/auth/login/");
  });
  // Returning with Back should show the latest review and sign-in state.
  window.addEventListener("pageshow", (event) => {
    if (event.persisted) window.location.reload();
  });
  load().catch((err) => showMessage(err.message, "error"));
}

async function apiRequest(path, method = "GET", body) {
  const headers = { Authorization: "Bearer " + localStorage.getItem("token") };
  if (body) headers["Content-Type"] = "application/json";
  let response;
  try {
    response = await fetch(path, { method, headers, body: JSON.stringify(body) });
  } catch {
    throw new Error("Could not reach HydroMax Shop. Check your connection and try again.");
  }
  if (response.status === 401 || response.status === 403) {
    localStorage.removeItem("token");
    window.location.replace("/auth/login/");
    throw new Error("Please sign in again.");
  }
  const data = await response.json().catch(() => ({}));
  if (!response.ok || !data.success) throw new Error(data.message || "The request failed. Please try again.");
  return data;
}

async function loadSelectedReview() {
  const id = new URLSearchParams(window.location.search).get("id");
  if (!id) throw new Error("Choose a review from My Reviews first.");
  const { reviews } = await apiRequest("/api/review/retrieve/all");
  const review = reviews.find((item) => String(item.id) === id);
  if (!review) throw new Error("Review unavailable. Choose a review from My Reviews.");
  return review;
}

function reviewCard(review) {
  const card = document.createElement("article");
  card.className = "review-panel";
  const product = document.createElement("h2");
  product.textContent = review.productName;
  const rating = document.createElement("p");
  rating.textContent = `Review #${review.id} · Rating ${review.rating}/5`;
  const body = document.createElement("p");
  body.className = "review-text";
  body.textContent = review.reviewText;
  const dates = document.createElement("div");
  dates.className = "review-meta";
  for (const [label, timestamp] of [["Created", review.createdAt], ["Updated", review.updatedAt]]) {
    const line = document.createElement("p");
    const time = document.createElement("time");
    time.dateTime = timestamp;
    time.textContent = new Date(timestamp).toLocaleString();
    line.append(label + " ", time);
    dates.append(line);
  }
  card.append(product, rating, body, dates);
  return card;
}

function enableReviewForm(submit, canSubmit = () => true) {
  const form = document.getElementById("reviewForm");
  const button = form.querySelector("button[type=submit]");
  function refreshButton() {
    button.disabled = form.inert || !canSubmit();
  }
  form.addEventListener("input", refreshButton);
  refreshButton();
  form.hidden = false;
  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (button.disabled) return;
    form.inert = true;
    refreshButton();
    try {
      await submit();
    } catch (err) {
      showMessage(err.message, "error");
    } finally {
      form.inert = false;
      refreshButton();
    }
  });
}

function readReviewFields() {
  return {
    rating: Number(document.getElementById("rating").value),
    reviewText: document.getElementById("reviewText").value,
  };
}
