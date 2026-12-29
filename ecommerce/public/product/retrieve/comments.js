function textElement(tag, text, className) {
  const element = document.createElement(tag);
  element.textContent = text;
  if (className) element.className = className;
  return element;
}

function timestamp(value) {
  const time = textElement("time", new Date(value).toLocaleString());
  time.dateTime = value;
  return time;
}

function actionButton(label, onClick) {
  const button = textElement("button", label);
  button.type = "button";
  button.addEventListener("click", onClick);
  return button;
}

function commentForm(label, submitLabel, onSubmit, onCancel) {
  const form = document.createElement("form");
  const field = textElement("label", label);
  const input = document.createElement("textarea");
  input.required = true;
  input.rows = 2;
  field.append(input);
  const submit = textElement("button", submitLabel);
  submit.type = "submit";
  form.append(field, submit);
  if (onCancel) form.append(actionButton("Cancel", onCancel));
  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (await onSubmit(input.value)) form.reset();
  });
  return form;
}

async function displayReview(list, review) {
  const viewerId = Number(localStorage.getItem("memberId"));
  const ownReview = review.memberId === viewerId;
  const card = document.createElement("article");
  card.className = "discussion";
  const meta = textElement("p", `Rating ${review.rating}/5 · Updated `, "discussion-meta");
  meta.append(timestamp(review.updatedAt));
  const status = document.createElement("p");
  status.setAttribute("role", "status");
  const controls = document.createElement("div");
  const thread = document.createElement("ul");
  thread.className = "thread";
  controls.append(thread);
  card.append(textElement("h3", review.memberUsername), meta, textElement("p", review.reviewText, "user-text"),
    textElement("h4", "Comments"), status, controls);
  list.append(card);

  function post(text, parentCommentId) {
    return changeComments("/api/comment/create", "POST", { reviewId: review.id, commentText: text, parentCommentId });
  }

  function renderComment(comment) {
    const item = document.createElement("li");
    const byline = textElement("p", comment.username + " · ", "discussion-meta");
    byline.append(timestamp(comment.createdAt));
    item.append(byline, textElement("p", comment.commentText, "user-text"));
    const ownComment = comment.memberId === viewerId;
    if (!ownReview || !ownComment) {
      const editor = document.createElement("div");
      const reply = actionButton("Reply", () => {
        reply.hidden = true;
        const form = commentForm("Reply to " + comment.username, "Post reply",
          (text) => post(text, comment.id), () => {
            editor.replaceChildren();
            reply.hidden = false;
            reply.focus();
          });
        editor.append(form);
        form.querySelector("textarea").focus();
      });
      item.append(reply, editor);
    }
    if (ownComment) {
      item.append(actionButton("Delete", () => changeComments("/api/comment/delete", "DELETE", { commentId: comment.id })));
    }
    return item;
  }

  async function refreshComments(successMessage = "") {
    controls.inert = true;
    try {
      const { comments } = await apiRequest("/api/comment/retrieve/" + encodeURIComponent(review.id));
      // Build every node first: a promoted reply or its parent can occur anywhere in the result.
      const nodes = new Map(comments.map((comment) => [comment.id, renderComment(comment)]));
      const roots = document.createDocumentFragment();
      for (const comment of comments) {
        const parent = nodes.get(comment.parentCommentId);
        if (parent) {
          let children = parent.querySelector(":scope > ul");
          if (!children) {
            children = document.createElement("ul");
            parent.append(children);
          }
          children.append(nodes.get(comment.id));
        } else {
          roots.append(nodes.get(comment.id));
        }
      }
      thread.replaceChildren(roots);
      status.className = successMessage ? "feedback success" : "feedback";
      status.textContent = [successMessage, !comments.length && "No comments yet."].filter(Boolean).join(" ");
    } catch (err) {
      thread.replaceChildren();
      status.className = "feedback error";
      status.textContent = [successMessage, "Could not load comments.", err.message].filter(Boolean).join(" ");
      const retry = actionButton("Reload comments", () => {
        refreshComments(successMessage);
      });
      const row = document.createElement("li");
      row.append(retry);
      thread.append(row);
    } finally {
      controls.inert = false;
    }
  }

  async function changeComments(path, method, body) {
    if (controls.inert) return false;
    controls.inert = true;
    try {
      const { message } = await apiRequest(path, method, body);
      await refreshComments(message);
      return true;
    } catch (err) {
      status.className = "feedback error";
      status.textContent = err.message;
      return false;
    } finally {
      controls.inert = false;
    }
  }

  if (!ownReview) {
    controls.append(commentForm("Add a comment", "Post comment", (text) => post(text, null)));
  }
  status.textContent = "Loading comments…";
  await refreshComments();
}
