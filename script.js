/*
 * Denis' New Old Website — vanilla JS only.
 * Tabs (with arrow-key navigation) and expandable tree views.
 * Without JS everything stays visible; JS only wires up the controls.
 */
(function () {
  "use strict";

  /* ------------------------------------------------------------------ tabs */
  var tabs = Array.prototype.slice.call(document.querySelectorAll('[role="tab"]'));

  function selectTab(tab, focus) {
    tabs.forEach(function (t) {
      var selected = t === tab;
      t.setAttribute("aria-selected", selected ? "true" : "false");
      t.tabIndex = selected ? 0 : -1;
      var panel = document.getElementById(t.getAttribute("aria-controls"));
      if (panel) {
        if (selected) {
          panel.removeAttribute("hidden");
        } else {
          panel.setAttribute("hidden", "");
        }
      }
    });
    if (focus) {
      tab.focus();
    }
  }

  tabs.forEach(function (tab, index) {
    tab.addEventListener("click", function () {
      selectTab(tab, false);
    });
    tab.addEventListener("keydown", function (event) {
      var next = null;
      switch (event.key) {
        case "ArrowRight":
          next = tabs[(index + 1) % tabs.length];
          break;
        case "ArrowLeft":
          next = tabs[(index - 1 + tabs.length) % tabs.length];
          break;
        case "Home":
          next = tabs[0];
          break;
        case "End":
          next = tabs[tabs.length - 1];
          break;
        default:
          return;
      }
      event.preventDefault();
      selectTab(next, true);
    });
  });

  /* ------------------------------------------------------------- tree views */
  // Each toggle button sits in the <li role="treeitem"> it expands/collapses;
  // the branch list is that item's direct <ul role="group"> child.
  var toggles = document.querySelectorAll(".tree-toggle");

  Array.prototype.forEach.call(toggles, function (button) {
    button.addEventListener("click", function () {
      var item = button.closest('[role="treeitem"]');
      if (!item) {
        return;
      }
      var branch = item.querySelector(":scope > ul");
      if (!branch) {
        return;
      }
      var expanded = item.getAttribute("aria-expanded") === "true";
      var label = button.getAttribute("aria-label") || "";
      var name = label.replace(/^(Expand|Collapse)\s+/i, "");

      item.setAttribute("aria-expanded", expanded ? "false" : "true");
      branch.hidden = expanded;
      button.textContent = expanded ? "+" : "-";
      button.setAttribute(
        "aria-label",
        (expanded ? "Expand " : "Collapse ") + name
      );
    });
  });

  /* ---------------------------------------------------------- project list */
  // Classic ListView selection: clicking or tabbing to an entry marks it
  // selected (navy label highlight) and clears the previous selection.
  // The links themselves keep their normal behaviour (open in new tab).
  var projects = document.querySelectorAll(".project");

  function selectProject(link) {
    Array.prototype.forEach.call(projects, function (p) {
      p.classList.toggle("selected", p === link);
    });
  }

  Array.prototype.forEach.call(projects, function (link) {
    link.addEventListener("click", function () {
      selectProject(link);
    });
    link.addEventListener("focus", function () {
      selectProject(link);
    });
  });
})();
