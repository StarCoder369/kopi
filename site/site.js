const calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
const mouse = window.matchMedia("(hover: hover) and (pointer: fine)").matches;
const clamp = (value, low = 0, high = 1) => Math.min(high, Math.max(low, value));

/* The opening line, sung once word by word. */
const sung = document.querySelector(".sung");
const spoken = sung.dataset.sing.split(" ").map((text) => {
  const span = document.createElement("span");
  span.textContent = text + " ";
  sung.append(span);
  return span;
});
spoken.forEach((span, i) => (calm ? span.classList.add("on") : setTimeout(() => span.classList.add("on"), 500 + i * 330)));

/* The player: how far the page is through the section picks the clip and the moment in it. */
const player = document.querySelector(".player");
const sticky = player.querySelector(".sticky");
const videos = [...player.querySelectorAll("video")];
const captions = [...player.querySelectorAll(".captions article")];
const bar = player.querySelector(".songbar");
const fills = [];

videos.forEach((video, i) => {
  const item = document.createElement("li");
  const button = document.createElement("button");
  button.type = "button";
  button.innerHTML = `<i><b></b></i><span></span>`;
  button.querySelector("span").textContent = video.dataset.name;
  button.setAttribute("aria-label", video.dataset.name);
  button.addEventListener("click", () => {
    const span = player.offsetHeight - innerHeight;
    scrollSmoothlyTo(player.offsetTop + span * ((i + 0.45) / videos.length));
  });
  item.append(button);
  bar.append(item);
  fills.push(button.querySelector("b"));
});

if (calm) {
  videos.forEach((video, i) => {
    const figure = document.createElement("figure");
    figure.className = "still";
    const image = new Image();
    image.src = video.poster;
    image.alt = `${video.dataset.name} style`;
    figure.append(image, captions[i].cloneNode(true));
    figure.lastChild.classList.add("on");
    sticky.append(figure);
  });
}

// Clips are fetched only as they come near, and held whole in memory so that moving through them
// never waits on the network.
function load(video) {
  if (!video || video.dataset.asked) return;
  video.dataset.asked = "yes";
  fetch(video.dataset.src)
    .then((response) => (response.ok ? response.blob() : Promise.reject()))
    .then((blob) => {
      video.preload = "auto";
      video.src = URL.createObjectURL(blob);
    })
    .catch(() => { delete video.dataset.asked; });
}

let shown = -1;
function play() {
  if (calm) return;
  const box = player.getBoundingClientRect();
  const through = clamp(-box.top / (box.height - innerHeight));
  const at = clamp(through * videos.length, 0, videos.length - 0.001);
  const index = Math.floor(at);
  const part = at - index;
  // The screen grows into place as the section arrives.
  sticky.style.setProperty("--grow", String(0.86 + 0.14 * clamp(1 - box.top / innerHeight)));
  if (index !== shown) {
    shown = index;
    videos.forEach((video, i) => video.classList.toggle("on", i === index));
    captions.forEach((caption, i) => caption.classList.toggle("on", i === index));
    bar.querySelectorAll("button").forEach((button, i) => button.setAttribute("aria-current", String(i === index)));
    document.documentElement.style.setProperty("--tint", captions[index].dataset.tint);
    load(videos[index]);
    load(videos[index + 1]);
  }
  fills.forEach((fill, i) => { fill.style.transform = `scaleX(${i < index ? 1 : i > index ? 0 : part})`; });
  const video = videos[index];
  if (video.duration && !video.seeking) {
    const wanted = part * (video.duration - 0.05);
    if (Math.abs(video.currentTime - wanted) > 0.03) video.currentTime = wanted;
  }
}

/* Heavier scrolling for mouse and trackpad: the wheel sets a destination and the page eases to it.
   Keyboard, scroll bar and touch scroll as they normally do. */
const heavy = mouse && !calm;
let goal = scrollY, gliding = false, before = 0, left = scrollY;
const bottom = () => document.documentElement.scrollHeight - innerHeight;

function glide(now) {
  // Something else moved the page (scroll bar, find, a script): let go of it.
  if (!gliding || Math.abs(scrollY - left) > 3) {
    gliding = false;
    goal = scrollY;
    return;
  }
  const step = Math.min(0.05, (now - before) / 1000 || 0.016);
  before = now;
  const next = scrollY + (goal - scrollY) * (1 - Math.exp(-4.5 * step));
  if (Math.abs(goal - next) < 0.6) {
    window.scrollTo({ top: goal, behavior: "instant" });
    gliding = false;
    return;
  }
  // Moves at least a point, since scroll positions are rounded.
  const to = Math.abs(next - scrollY) < 1 ? scrollY + Math.sign(goal - scrollY) : next;
  window.scrollTo({ top: to, behavior: "instant" });
  left = scrollY;
  requestAnimationFrame(glide);
}

function scrollSmoothlyTo(y) {
  if (!heavy) return window.scrollTo({ top: y, behavior: calm ? "auto" : "smooth" });
  goal = clamp(y, 0, bottom());
  if (!gliding) { gliding = true; before = performance.now(); left = scrollY; requestAnimationFrame(glide); }
}

if (heavy) {
  addEventListener("wheel", (event) => {
    // Leave zooming and sideways scrolling alone.
    if (event.ctrlKey || Math.abs(event.deltaX) > Math.abs(event.deltaY)) return;
    event.preventDefault();
    const unit = event.deltaMode === 1 ? 32 : event.deltaMode === 2 ? innerHeight : 1;
    // A fast flick is capped, so no single movement races through a whole style.
    const push = clamp(event.deltaY * unit * 0.45, -60, 60);
    const from = gliding ? goal : scrollY;
    // Nor can flicks stack up far ahead of the page.
    scrollSmoothlyTo(clamp(from + push, scrollY - innerHeight * 0.4, scrollY + innerHeight * 0.4));
  }, { passive: false });
  // Any other way of scrolling takes over at once.
  addEventListener("keydown", () => { gliding = false; goal = scrollY; });
  addEventListener("pointerdown", () => { goal = scrollY; });
  document.querySelectorAll('a[href^="#"]').forEach((link) => link.addEventListener("click", (event) => {
    const target = document.querySelector(link.getAttribute("href"));
    if (!target) return;
    event.preventDefault();
    scrollSmoothlyTo(target.getBoundingClientRect().top + scrollY);
    history.replaceState(null, "", link.getAttribute("href"));
  }));
}

let queued = false;
const update = () => { queued = false; play(); };
addEventListener("scroll", () => { if (!queued) { queued = true; requestAnimationFrame(update); } }, { passive: true });
addEventListener("resize", update);
videos.forEach((video) => { video.addEventListener("loadeddata", update); video.addEventListener("seeked", update); });
update();

/* The song: Spotify's player takes the button's place once asked for. */
const deck = document.getElementById("deck");
document.getElementById("load-song").addEventListener("click", () => {
  const frame = document.createElement("iframe");
  frame.src = `https://open.spotify.com/embed/track/${deck.dataset.track}`;
  frame.title = "Spotify player: PRIDE. by Kendrick Lamar";
  frame.allow = "autoplay; clipboard-write; encrypted-media; picture-in-picture";
  deck.replaceChildren(frame);
  frame.focus();
});

/* Terminal command. */
const copy = document.getElementById("copy");
copy.addEventListener("click", async () => {
  try {
    await navigator.clipboard.writeText(document.getElementById("command").textContent);
    copy.textContent = "Copied";
  } catch {
    getSelection().selectAllChildren(document.getElementById("command"));
    copy.textContent = "Press ⌘C";
  }
  setTimeout(() => { copy.textContent = "Copy"; }, 1800);
});

// Points the buttons straight at the newest disk image; without this they open the release page.
fetch("https://api.github.com/repos/amnotpopichu/kopi/releases/latest")
  .then((response) => (response.ok ? response.json() : Promise.reject()))
  .then((release) => {
    const image = release.assets.find((asset) => asset.name.endsWith(".dmg"));
    if (!image) return;
    document.querySelectorAll(".download").forEach((link) => { link.href = image.browser_download_url; });
    document.querySelectorAll(".need").forEach((note) => {
      note.textContent = `Version ${release.tag_name.replace(/^v/, "")}, ${(image.size / 1048576).toFixed(1)} MB. Free. macOS 14.2 or later, Apple silicon.`;
    });
  })
  .catch(() => {});
