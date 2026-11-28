function standaloneLink(element) {
  const link = element?.firstElementChild;
  if (
    link?.tagName === "A" &&
    element.children.length === 1 &&
    element.textContent.trim() === link.textContent.trim()
  ) {
    return link;
  }
}

function downloadKey(value) {
  try {
    const url = new URL(value);
    if (["https:", "http:"].includes(url.protocol)) {
      // A stored translation may still link to the original download host.
      return url.pathname + url.search;
    }
  } catch {
    return;
  }
}

function downloadListKeys(element) {
  if (element?.tagName !== "UL") {
    return [];
  }
  return Array.from(element.children).map((item) => {
    if (item.tagName === "LI") {
      return downloadKey(standaloneLink(item)?.getAttribute("href"));
    }
  });
}

export function translatedChangelogs(cooked, project) {
  const container = document.implementation
    .createHTMLDocument("")
    .createElement("div");
  container.innerHTML = cooked || "";
  const changelogs = {};
  for (const block of Array.from(container.children)) {
    if (block.tagName !== "BLOCKQUOTE") {
      continue;
    }
    const marker = block.firstElementChild;
    const href = standaloneLink(marker)?.getAttribute("href");
    const release = project.releases.find(
      (item) =>
        href === `${project.official_url}#vsmod-changelog-${item.release_id}`
    );
    if (release) {
      marker.remove();
      changelogs[release.release_id] = block.innerHTML;
      block.remove();
    }
  }
  return { cooked: container.innerHTML, changelogs };
}

export function cleanDescription(cooked, project) {
  if (!cooked || !project.official_url) {
    return cooked;
  }

  const container = document.implementation
    .createHTMLDocument("")
    .createElement("div");
  container.innerHTML = translatedChangelogs(cooked, project).cooked;
  const footer = container.lastElementChild;
  if (
    footer?.tagName !== "P" ||
    standaloneLink(footer)?.getAttribute("href") !== project.official_url
  ) {
    return container.innerHTML;
  }

  // Old first posts included a generated heading/list immediately before the
  // source link. Match their structure and release URLs, including in AI text.
  const list = footer.previousElementSibling;
  const heading = list?.previousElementSibling;
  const keys = downloadListKeys(list);
  const downloads = new Set(
    project.releases.flatMap((release) => [
      downloadKey(release.download_url),
      downloadKey(release.upstream_download_url),
    ])
  );
  downloads.delete(undefined);
  if (
    heading?.tagName === "H2" &&
    keys.length > 0 &&
    keys.every((key) => downloads.has(key))
  ) {
    // Authors can also include release links. Only remove an extra list beyond
    // those present in the upstream description, preserving translated labels.
    const original = container.ownerDocument.createElement("div");
    original.innerHTML = project.description_cooked || "";
    const signature = JSON.stringify(keys);
    const countLists = (element) =>
      Array.from(element.querySelectorAll("ul")).filter(
        (node) => JSON.stringify(downloadListKeys(node)) === signature
      ).length;
    if (countLists(container) > countLists(original)) {
      heading.remove();
      list.remove();
    }
  }
  footer.remove();
  return container.innerHTML;
}
