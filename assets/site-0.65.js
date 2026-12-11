"use strict";

const keywords = new Set("and as async await borrow break case const constant continue def else elseif enum export false for if import in internal lambda local match module move mut mutable not or pass pure record ref return returns scope true uses while with".split(" "));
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
  const menu = document.querySelector("#chapter-menu");
  const sidebar = menu.closest(".doc-sidebar");
  const advanced = menu.querySelector("#advanced-chapters");
  const advancedSummary = advanced.querySelector("summary");
  const chapters = [...menu.querySelectorAll(".doc-index a, #advanced-chapters > summary")].map((entry) => ({
    entry,
    target: document.getElementById(entry === advancedSummary ? "advanced-features" : entry.hash.slice(1)),
    advanced: advanced.contains(entry)
  }));
  const narrow = window.matchMedia("(max-width: 680px)");
  const articles = [];
  let current = chapters[0];
  let marked = menu.querySelector("[aria-current]");
  let anchorY = null;
  let scrollFrame = 0;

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
    const entry = current.advanced && !advanced.open ? advancedSummary : current.entry;
    if (marked === entry) return;
    marked?.removeAttribute("aria-current");
    entry.setAttribute("aria-current", "location");
    marked = entry;

    if (!narrow.matches && !search.contains(document.activeElement) && results.hidden) {
      const item = entry.getBoundingClientRect();
      const bounds = sidebar.getBoundingClientRect();
      if (item.top < bounds.top) sidebar.scrollTop += item.top - bounds.top;
      else if (item.bottom > bounds.bottom) sidebar.scrollTop += item.bottom - bounds.bottom;
    }
  }

  function selectChapter(chapter) {
    if (chapter.advanced && !current.advanced) advanced.open = true;
    current = chapter;
    markChapter();
  }

  function updateReadingPosition() {
    scrollFrame = 0;
    if (anchorY === window.scrollY) return;
    anchorY = null;

    const root = document.documentElement;
    if (window.scrollY > 0 && window.scrollY + window.innerHeight >= root.scrollHeight - 1) {
      selectChapter(chapters.at(-1));
      return;
    }

    const readingLine = (parseFloat(getComputedStyle(root).scrollPaddingTop) || 0) + 8;
    let chapter = chapters[0];
    for (const candidate of chapters) {
      if (candidate.target.getBoundingClientRect().top > readingLine) break;
      chapter = candidate;
    }
    selectChapter(chapter);
  }

  function queueReadingPosition() {
    if (!scrollFrame) scrollFrame = requestAnimationFrame(updateReadingPosition);
  }

  function markLocation() {
    const target = document.getElementById(location.hash.slice(1));
    const chapter = target && chapters.findLast(({ target: heading }) =>
      heading === target || (heading.compareDocumentPosition(target) & Node.DOCUMENT_POSITION_FOLLOWING)
    );
    anchorY = chapter ? window.scrollY : null;
    if (chapter) {
      if (chapter.advanced && chapter.entry !== advancedSummary) advanced.open = true;
      selectChapter(chapter);
    } else {
      queueReadingPosition();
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
    markLocation();
  });
  advanced.addEventListener("toggle", markChapter);
  window.addEventListener("scroll", queueReadingPosition, { passive: true });
  window.addEventListener("resize", () => {
    anchorY = null;
    queueReadingPosition();
  });
  window.addEventListener("hashchange", markLocation);
  window.addEventListener("pageshow", markLocation);
  markLocation();
}
