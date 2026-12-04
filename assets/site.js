"use strict";

const keywords = new Set("and as async await borrow break case constant continue def else elseif enum export false for if import in internal lambda local match module move mutable not or pass pure record ref return returns scope true uses while with".split(" "));
const types = new Set("array bool f32 f64 i8 i32 mutableSlice option result slice string text u32 u8 unit usize".split(" "));
const dahlToken = /##[\s\S]*?(?:##|$)|#[^\r\n]*|(?:\bf)?"(?:[^"\\]|\\.)*"|\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?(?:usize|u32|i32|i8|u8|f32|f64)?\b|\b[A-Za-z_][A-Za-z0-9_]*\b/g;

for (const code of document.querySelectorAll(".language-dahl")) {
  const source = code.textContent;
  const parts = document.createDocumentFragment();
  let previous = 0;

  for (const token of source.matchAll(dahlToken)) {
    const value = token[0];
    let kind = "";
    if (value.startsWith("#")) kind = "comment";
    else if (value.startsWith('"') || value.startsWith('f"')) kind = "string";
    else if (/^\d/.test(value)) kind = "number";
    else if (keywords.has(value)) kind = "keyword";
    else if (types.has(value)) kind = "type";
    if (!kind) continue;

    parts.append(source.slice(previous, token.index));
    const span = document.createElement("span");
    span.className = "token-" + kind;
    span.textContent = value;
    parts.append(span);
    previous = token.index + value.length;
  }

  parts.append(source.slice(previous));
  code.replaceChildren(parts);
}

function copyWithSelection(text, button) {
  const field = document.createElement("textarea");
  field.className = "sr-only";
  field.value = text;
  field.readOnly = true;
  document.body.append(field);
  try {
    field.select();
    if (!document.execCommand("copy")) throw new Error("Copy unavailable");
  } finally {
    field.remove();
    button.focus();
  }
}

const copyStatus = document.querySelector("#copy-status");
for (const button of document.querySelectorAll(".copy-button")) {
  const code = button.closest(".code-block").querySelector("code");
  const label = button.closest(".code-header").querySelector("span").textContent;
  let resetLabel;
  button.setAttribute("aria-label", "Copy " + label);
  button.hidden = false;
  button.addEventListener("click", async () => {
    try {
      if (navigator.clipboard) {
        try {
          await navigator.clipboard.writeText(code.textContent);
        } catch {
          copyWithSelection(code.textContent, button);
        }
      } else {
        copyWithSelection(code.textContent, button);
      }
      button.textContent = "Copied";
      copyStatus.textContent = label + " copied to the clipboard.";
    } catch {
      button.textContent = "Select code";
      copyStatus.textContent = "Clipboard access is unavailable. Select the code and copy it manually.";
    }
    clearTimeout(resetLabel);
    resetLabel = setTimeout(() => { button.textContent = "Copy"; }, 2000);
  });
}

const search = document.querySelector(".doc-search");
if (search) {
  const input = search.querySelector("#doc-query");
  const results = search.querySelector("#doc-results");
  const searchStatus = search.querySelector("#search-status");
  const chapters = [...document.querySelectorAll(".doc-index a")];
  const menu = document.querySelector("#chapter-menu");
  const narrow = window.matchMedia("(max-width: 680px)");
  const articles = [];

  for (const section of document.querySelectorAll(".doc-section")) {
    const chapter = section.querySelector("h2").textContent;
    articles.push({ id: section.id, title: chapter, text: section.textContent });
    for (const heading of section.querySelectorAll("h3[id]")) {
      let text = heading.textContent;
      for (let node = heading.nextElementSibling; node && node.tagName !== "H3"; node = node.nextElementSibling) {
        text += " " + node.textContent;
      }
      articles.push({ id: heading.id, title: heading.textContent, text });
    }
  }

  function markChapter() {
    const section = document.getElementById(location.hash.slice(1))?.closest(".doc-section");
    const active = section ? "#" + section.id : chapters[0].hash;
    for (const entry of chapters) {
      if (entry.hash === active) entry.setAttribute("aria-current", "location");
      else entry.removeAttribute("aria-current");
    }
  }

  function updateSearch() {
    const terms = input.value.toLowerCase().match(/[a-z0-9_]+/g) ?? [];
    results.replaceChildren();
    results.hidden = terms.length === 0;
    if (results.hidden) {
      searchStatus.textContent = "";
      return;
    }

    const matches = articles
      .map((entry) => {
        const text = entry.text.toLowerCase();
        const title = entry.title.toLowerCase();
        const score = terms.every((term) => text.includes(term))
          ? 1 + terms.filter((term) => title.includes(term)).length
          : 0;
        return { ...entry, score };
      })
      .filter((entry) => entry.score > 0)
      .sort((a, b) => b.score - a.score)
      .slice(0, 8);

    for (const entry of matches) {
      const item = document.createElement("li");
      const link = document.createElement("a");
      link.href = "#" + entry.id;
      link.textContent = entry.title;
      item.append(link);
      results.append(item);
    }

    if (matches.length === 0) {
      const empty = document.createElement("li");
      empty.className = "empty";
      empty.textContent = "No matching sections.";
      results.append(empty);
    }
    searchStatus.textContent = matches.length + " matching sections.";
  }

  search.hidden = false;
  menu.open = !narrow.matches;
  narrow.addEventListener("change", () => { menu.open = !narrow.matches; });
  input.addEventListener("input", updateSearch);
  input.addEventListener("keydown", (event) => {
    if (event.key === "Enter" && !results.hidden) results.querySelector("a")?.click();
    if (event.key === "Escape") {
      input.value = "";
      updateSearch();
    }
  });

  menu.addEventListener("click", (event) => {
    const link = event.target.closest("a[href^='#']");
    if (!link) return;
    const section = document.getElementById(link.hash.slice(1));
    if (!section) return;
    event.preventDefault();
    input.value = "";
    updateSearch();
    if (narrow.matches) menu.open = false;
    if (location.hash !== link.hash) history.pushState(null, "", link.hash);
    section.scrollIntoView();
    const heading = section.matches("h3") ? section : section.querySelector("h2");
    heading.setAttribute("tabindex", "-1");
    heading.focus({ preventScroll: true });
    markChapter();
  });
  window.addEventListener("hashchange", markChapter);
  markChapter();
}
