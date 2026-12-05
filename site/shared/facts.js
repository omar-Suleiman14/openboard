window.FACTS = {
  name: "OpenBoard",
  version: "0.1.0",
  macos: "macOS 15 or later",
  appSize: "3.6 MB",
  idleCpu: "0.03%",
  idleRam: "45 MB",
  accounts: "0",
  repo: "https://github.com/igorsyrbu/openboard",
  dmg: "https://github.com/igorsyrbu/openboard/releases/latest/download/OpenBoard.dmg",
  releases: "https://github.com/igorsyrbu/openboard/releases",
  build: "https://github.com/igorsyrbu/openboard#build-from-source",
  license: "https://github.com/igorsyrbu/openboard/blob/main/LICENSE",
};

(() => {
  const facts = window.FACTS;
  const fill = () => {
    for (const el of document.querySelectorAll("[data-fact]")) {
      const value = facts[el.dataset.fact];
      if (value !== undefined) el.textContent = value;
    }
    for (const el of document.querySelectorAll("[data-fact-href]")) {
      const value = facts[el.dataset.factHref];
      if (value !== undefined) el.setAttribute("href", value);
    }
  };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", fill);
  else fill();
})();
