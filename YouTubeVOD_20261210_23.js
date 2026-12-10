/*!
 * @name YouTube
 * @description Public YouTube video catalog, search, channels, playlists and direct playback.
 * @version 1.1.3-playlist-cache-random-entry
 * @author Aloha
 *
 * Yingxia / tvbox-silicon JavaScript spider (QuickJS compatible).
 * Only public, directly playable streams are returned. No login, DRM or signature bypass.
 */

const YT_ORIGIN = "https://www.youtube.com";
const YT_API = "https://youtubei.googleapis.com/youtubei/v1/";
const YT_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
const YT_DEFAULT_KEY = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8";
let ytConfig = { key: YT_DEFAULT_KEY, version: "2.20260708.00.00", sts: 0, visitorData: "", bootstrap: "not-run", bootstrapLength: 0 };
let ytLastError = "";

function ytText(value) {
  if (value == null) return "";
  if (typeof value === "string") return value;
  if (Array.isArray(value)) return value.map(ytText).join("");
  if (typeof value === "object") {
    if (value.simpleText) return value.simpleText;
    if (typeof value.content === "string") return value.content;
    if (Array.isArray(value.runs)) return value.runs.map(function (x) { return x.text || ""; }).join("");
  }
  return "";
}

function ytWalk(value, predicate, out) {
  out = out || [];
  if (!value || typeof value !== "object") return out;
  if (predicate(value)) out.push(value);
  if (Array.isArray(value)) value.forEach(function (x) { ytWalk(x, predicate, out); });
  else Object.keys(value).forEach(function (key) { ytWalk(value[key], predicate, out); });
  return out;
}

function ytFirst(value, predicate) {
  const found = ytWalk(value, predicate, []);
  return found.length ? found[0] : null;
}

function ytReq(url, options) {
  const response = req(url, options || {});
  if (!response || Number(response.code || 0) < 200 || Number(response.code || 0) >= 300) {
    const status = Number(response && response.code || 0);
    let detail = response && response.content != null ? String(response.content) : "";
    try {
      const parsed = JSON.parse(detail);
      if (parsed && parsed.error) {
        detail = String(parsed.error.message || detail);
        if (Array.isArray(parsed.error.errors) && parsed.error.errors.length) {
          detail += " [" + parsed.error.errors.map(function (x) { return x.reason || x.message || ""; }).filter(Boolean).join(", ") + "]";
        }
      }
    } catch (_) {}
    if (detail.length > 700) detail = detail.slice(0, 700);
    throw new Error("[YouTubeVOD 20261210.21] YouTube HTTP " + status + " for " + url.split("?")[0] +
      (detail ? ": " + detail : " (empty response body)"));
  }
  return response.content == null ? "" : response.content;
}

function ytBootstrap() {
  try {
    const html = ytReq(YT_ORIGIN + "/", {
      headers: { "User-Agent": YT_UA, "Accept-Language": "en-US,en;q=0.9" },
      timeout: 15000
    });
    ytConfig.bootstrap = "ok";
    ytConfig.bootstrapLength = html.length;
    const key = html.match(/"INNERTUBE_API_KEY"\s*:\s*"([^"]+)"/) || html.match(/"innertubeApiKey"\s*:\s*"([^"]+)"/);
    const version = html.match(/"INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)"/) || html.match(/"INNERTUBE_CONTEXT_CLIENT_VERSION"\s*:\s*"([^"]+)"/);
    const sts = html.match(/"signatureTimestamp"\s*:\s*(\d+)/);
    const visitor = html.match(/"visitorData"\s*:\s*"([^"]+)"/);
    if (visitor) ytConfig.visitorData = visitor[1];
    if (key) ytConfig.key = key[1];
    if (version && /^\d+(?:\.\d+)+$/.test(version[1])) ytConfig.version = version[1];
    if (sts) ytConfig.sts = Number(sts[1]);
  } catch (error) {
    ytConfig.bootstrap = "fallback";
    ytLastError = "YouTube page bootstrap unavailable; using fallback client metadata: " + String(error);
  }
}

function ytApi(endpoint, payload, client) {
  const selected = client || { name: "WEB", version: ytConfig.version, id: "1" };
  const clientVersion = selected.version || ytConfig.version;
  const clientContext = Object.assign({
    clientName: selected.name,
    clientVersion: clientVersion,
    hl: "en",
    gl: "US"
  }, selected.context || {});
  if (ytConfig.visitorData) clientContext.visitorData = ytConfig.visitorData;
  const body = {
    context: {
      request: { internalExperimentFlags: [], useSsl: true },
      client: clientContext,
      user: { lockedSafetyMode: false }
    }
  };
  if (selected.thirdParty) body.context.thirdParty = selected.thirdParty;
  Object.keys(payload || {}).forEach(function (key) { body[key] = payload[key]; });
  if (ytConfig.sts > 0 && endpoint === "player") {
    body.playbackContext = { contentPlaybackContext: { signatureTimestamp: ytConfig.sts } };
  }
  const requestUrl = YT_API + endpoint + "?key=" + encodeURIComponent(ytConfig.key || YT_DEFAULT_KEY) + "&prettyPrint=false";
  let text;
  try {
    text = ytReq(requestUrl, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "User-Agent": selected.ua || YT_UA,
        "Origin": YT_ORIGIN,
        "Referer": YT_ORIGIN + "/",
        "X-YouTube-Client-Name": String(selected.id || "1"),
        "X-YouTube-Client-Version": clientVersion,
        "Accept-Language": "en-US,en;q=0.9"
      },
      body: JSON.stringify(body),
      timeout: 20000
    });
  } catch (error) {
    const id = payload && payload.browseId ? String(payload.browseId) :
      (payload && payload.videoId ? "videoId-present" : (payload && payload.query ? "search-query-present" : "none"));
    throw new Error(String(error && error.message || error) +
      " [client=" + selected.name + "/" + clientVersion +
      "; bootstrap=" + ytConfig.bootstrap +
      "; homepageBytes=" + ytConfig.bootstrapLength +
      "; apiKey=present" +
      "; visitorData=" + (ytConfig.visitorData ? "present" : "missing") +
      "; payload=" + id + "]");
  }
  let data;
  try { data = JSON.parse(text); }
  catch (_) { throw new Error("YouTube " + endpoint + " returned invalid JSON"); }
  if (data && data.error) throw new Error("YouTube " + endpoint + ": " + String(data.error.message || "API error"));
  return data;
}


function ytPlayer(videoId) {
  const ua = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
  if (!ytConfig.visitorData) throw new Error("Player 需要有效 visitorData，但首页未提供");
  const version = "1.02";
  const client = {
    clientName: "VISIONOS",
    clientVersion: version,
    deviceMake: "Apple",
    deviceModel: "RealityDevice17,1",
    userAgent: ua,
    osName: "visionOS",
    osVersion: "26.5.23O471",
    hl: "en",
    timeZone: "UTC",
    utcOffsetMinutes: 0,
    visitorData: ytConfig.visitorData
  };
  const body = {
    context: { client: client },
    videoId: videoId,
    playbackContext: { contentPlaybackContext: {
      vis: 0, splay: false, autoCaptionsDefaultOn: false,
      autonavState: "STATE_NONE", html5Preference: "HTML5_PREF_WANTS", lact: 0
    }},
    racyCheckOk: false,
    contentCheckOk: false
  };
  const url = "https://www.youtube.com/youtubei/v1/player";
  const raw = ytReq(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-YouTube-Client-Name": "101",
      "X-YouTube-Client-Version": version,
      "X-Goog-Visitor-Id": ytConfig.visitorData,
      "Origin": YT_ORIGIN,
      "Referer": YT_ORIGIN + "/",
      "User-Agent": ua,
      "Accept-Language": "en-US,en;q=0.9"
    },
    body: JSON.stringify(body),
    timeout: 20000
  });
  let data;
  try { data = JSON.parse(raw); }
  catch (_) { throw new Error("VISIONOS player returned invalid JSON"); }
  const status = data && data.playabilityStatus || {};
  if (status.status !== "OK") {
    throw new Error("VISIONOS " + (status.status || "unknown") + ": " + (status.reason || ""));
  }
  return data;
}

function ytThumb(item, videoId) {
  let entries = [];
  ytWalk(item, function (node) {
    if (Array.isArray(node.thumbnails)) {
      node.thumbnails.forEach(function (x) {
        if (x && typeof x.url === "string") entries.push({ url: x.url, width: Number(x.width || 0), height: Number(x.height || 0) });
      });
    }
    return false;
  }, []);
  entries.sort(function (a, b) { return b.width * b.height - a.width * a.height; });
  return entries.length ? entries[0].url : (videoId ? "https://i.ytimg.com/vi/" + videoId + "/hqdefault.jpg" : "");
}

function ytVideoRenderer(node) {
  const r = node && (node.videoRenderer || node.gridVideoRenderer || node.compactVideoRenderer || node.playlistVideoRenderer);
  const lockup = node && (node.lockupViewModel ||
    (node.richItemRenderer && node.richItemRenderer.content && node.richItemRenderer.content.lockupViewModel) ||
    (node.richGridRenderer && node.richGridRenderer.content && node.richGridRenderer.content.lockupViewModel));
  if (lockup && lockup.contentType === "LOCKUP_CONTENT_TYPE_VIDEO") {
    const metadata = lockup.metadata && lockup.metadata.lockupMetadataViewModel || {};
    const image = lockup.contentImage && lockup.contentImage.thumbnailViewModel && lockup.contentImage.thumbnailViewModel.image;
    const sources = image && Array.isArray(image.sources) ? image.sources : [];
    const source = sources.length ? sources.slice().sort(function (a, b) {
      return Number(b.width || 0) - Number(a.width || 0);
    })[0] : null;
    const id = lockup.contentId || "";
    if (!/^[A-Za-z0-9_-]{11}$/.test(id)) return null;
    const title = ytText(metadata.title) || ytText(lockup.title) || "YouTube video";
    const rows = metadata.metadata && metadata.metadata.contentMetadataViewModel &&
      metadata.metadata.contentMetadataViewModel.metadataRows || [];
    const owner = rows.length && rows[0].metadataParts && rows[0].metadataParts.length
      ? ytText(rows[0].metadataParts[0].text) : "";
    const overlays = lockup.contentImage && lockup.contentImage.thumbnailViewModel &&
      lockup.contentImage.thumbnailViewModel.overlays || [];
    let duration = "";
    ytWalk(overlays, function (x) {
      if (x && x.thumbnailBadgeViewModel && x.thumbnailBadgeViewModel.text && !duration) {
        duration = ytText(x.thumbnailBadgeViewModel.text);
      }
      return false;
    }, []);
    return {
      vod_id: id, vod_name: title,
      vod_pic: source && source.url || "https://i.ytimg.com/vi/" + id + "/hqdefault.jpg",
      vod_remarks: duration, vod_actor: owner, vod_director: ""
    };
  }
  if (!r) return null;
  const id = r.videoId || "";
  if (!/^[A-Za-z0-9_-]{11}$/.test(id)) return null;
  const title = ytText(r.title) || ytText(r.headline) || "YouTube video";
  const owner = ytText(r.ownerText) || ytText(r.shortBylineText) || ytText(r.longBylineText);
  const duration = ytText(r.lengthText) || ytText(r.thumbnailOverlays && r.thumbnailOverlays[0] && r.thumbnailOverlays[0].thumbnailOverlayTimeStatusRenderer && r.thumbnailOverlays[0].thumbnailOverlayTimeStatusRenderer.text);
  const channel = ytFirst(r, function (x) { return x && x.browseEndpoint && /^UC/.test(x.browseEndpoint.browseId || ""); });
  return {
    vod_id: id,
    vod_name: title,
    vod_pic: ytThumb(r, id),
    vod_remarks: duration,
    vod_actor: owner,
    vod_director: channel ? ytText(channel) : ""
  };
}

function ytVideoList(data) {
  const nodes = ytWalk(data, function (x) {
    return x && (x.videoRenderer || x.gridVideoRenderer || x.compactVideoRenderer || x.playlistVideoRenderer ||
      x.lockupViewModel || (x.richItemRenderer && x.richItemRenderer.content && x.richItemRenderer.content.lockupViewModel) ||
      (x.richGridRenderer && x.richGridRenderer.content && x.richGridRenderer.content.lockupViewModel));
  }, []);
  const seen = {};
  const list = [];
  nodes.forEach(function (node) {
    const item = ytVideoRenderer(node);
    if (item && !seen[item.vod_id]) { seen[item.vod_id] = true; list.push(item); }
  });
  return list;
}

function ytPlaylistLockup(node) {
  const lockup = node && (node.lockupViewModel ||
    (node.richItemRenderer && node.richItemRenderer.content && node.richItemRenderer.content.lockupViewModel) ||
    (node.richGridRenderer && node.richGridRenderer.content && node.richGridRenderer.content.lockupViewModel));
  if (!lockup || lockup.contentType !== "LOCKUP_CONTENT_TYPE_PLAYLIST") return null;
  const metadata = lockup.metadata && lockup.metadata.lockupMetadataViewModel || {};
  const id = String(lockup.contentId || "");
  if (!id || /\s/.test(id)) return null;
  const title = ytText(metadata.title) || ytText(lockup.title) || "YouTube playlist";
  const image = lockup.contentImage && lockup.contentImage.thumbnailViewModel && lockup.contentImage.thumbnailViewModel.image;
  const sources = image && Array.isArray(image.sources) ? image.sources : [];
  const source = sources.slice().sort(function (a, b) { return Number(b.width || 0) - Number(a.width || 0); })[0];
  const rows = metadata.metadata && metadata.metadata.contentMetadataViewModel &&
    metadata.metadata.contentMetadataViewModel.metadataRows || [];
  let remarks = "";
  let owner = "";
  rows.forEach(function (row) {
    (row && row.metadataParts || []).forEach(function (part) {
      const value = ytText(part.text);
      if (!value) return;
      if (!owner) owner = value;
      if (/\b(video|videos|首|个视频)\b/i.test(value)) remarks = value;
    });
  });
  return { vod_id: "playlist:" + id, vod_name: title, vod_pic: source && source.url || "",
    vod_remarks: remarks, vod_actor: owner, vod_content: "" };
}

function ytPlaylistSearchList(data) {
  const nodes = ytWalk(data, function (x) {
    return x && (x.playlistRenderer || x.lockupViewModel ||
      (x.richItemRenderer && x.richItemRenderer.content && x.richItemRenderer.content.lockupViewModel) ||
      (x.richGridRenderer && x.richGridRenderer.content && x.richGridRenderer.content.lockupViewModel));
  }, []);
  const seen = {};
  const list = [];
  nodes.forEach(function (node) {
    let item = null;
    if (node.playlistRenderer) {
      const raw = node.playlistRenderer;
      const id = raw.playlistId || "";
      if (id) item = { vod_id: "playlist:" + id, vod_name: ytText(raw.title) || "YouTube playlist",
        vod_pic: ytThumb(raw, ""), vod_remarks: ytText(raw.videoCountShortText) || ytText(raw.videoCountText),
        vod_actor: ytText(raw.shortBylineText), vod_content: "" };
    } else item = ytPlaylistLockup(node);
    if (item && !seen[item.vod_id]) { seen[item.vod_id] = true; list.push(item); }
  });
  return list;
}

function ytCollectionList(data, kind) {
  const nodes = ytWalk(data, function (x) {
    return x && (kind === "channel" ? x.channelRenderer : x.playlistRenderer);
  }, []);
  const seen = {};
  return nodes.map(function (node) {
    const item = kind === "channel" ? node.channelRenderer : node.playlistRenderer;
    const id = kind === "channel" ? item.channelId : item.playlistId;
    if (!id || seen[id]) return null;
    seen[id] = true;
    const title = ytText(item.title) || (kind === "channel" ? "YouTube channel" : "YouTube playlist");
    return {
      vod_id: kind + ":" + id,
      vod_name: title,
      vod_pic: ytThumb(item, ""),
      vod_remarks: kind === "channel" ? ytText(item.videoCountText) : ytText(item.videoCountShortText),
      vod_actor: ytText(item.shortBylineText),
      vod_content: kind === "channel" ? ytText(item.subscriberCountText) : ""
    };
  }).filter(Boolean);
}

function ytTokenFromContinuationItem(item) {
  if (!item || typeof item !== "object") return "";
  const direct = item.continuationCommand;
  if (direct && typeof direct.token === "string" && direct.token) return direct.token;
  const view = item.continuationItemViewModel;
  const viewCommand = view && view.continuationCommand && view.continuationCommand.innertubeCommand &&
    view.continuationCommand.innertubeCommand.continuationCommand;
  if (viewCommand && typeof viewCommand.token === "string" && viewCommand.token) return viewCommand.token;
  const legacy = item.continuationItemRenderer;
  const legacyCommand = legacy && legacy.continuationEndpoint && legacy.continuationEndpoint.continuationCommand;
  if (legacyCommand && typeof legacyCommand.token === "string" && legacyCommand.token) return legacyCommand.token;
  const endpoint = item.continuationEndpoint && item.continuationEndpoint.continuationCommand;
  if (endpoint && typeof endpoint.token === "string" && endpoint.token) return endpoint.token;
  const buttonCommand = item.button && item.button.buttonViewModel && item.button.buttonViewModel.onTap &&
    item.button.buttonViewModel.onTap.innertubeCommand && item.button.buttonViewModel.onTap.innertubeCommand.continuationCommand;
  return buttonCommand && typeof buttonCommand.token === "string" ? buttonCommand.token : "";
}

function ytFindContinuationTokenDeep(value) {
  if (!value || typeof value !== "object") return "";
  const direct = ytTokenFromContinuationItem(value);
  if (direct) return direct;
  if (Array.isArray(value)) {
    for (let i = value.length - 1; i >= 0; i--) {
      const token = ytFindContinuationTokenDeep(value[i]);
      if (token) return token;
    }
  } else {
    const preferred = ["continuationItemViewModel", "continuationItemRenderer", "continuationEndpoint", "continuationCommand", "button"];
    for (let i = 0; i < preferred.length; i++) {
      if (value[preferred[i]]) {
        const token = ytFindContinuationTokenDeep(value[preferred[i]]);
        if (token) return token;
      }
    }
    const keys = Object.keys(value);
    for (let i = keys.length - 1; i >= 0; i--) {
      const token = ytFindContinuationTokenDeep(value[keys[i]]);
      if (token) return token;
    }
  }
  return "";
}

function ytIsVideoEntry(item) {
  if (!item || typeof item !== "object") return false;
  return !!(item.videoRenderer || item.gridVideoRenderer || item.compactVideoRenderer || item.playlistVideoRenderer ||
    item.lockupViewModel || (item.richItemRenderer && item.richItemRenderer.content && item.richItemRenderer.content.lockupViewModel) ||
    (item.richGridRenderer && item.richGridRenderer.content && item.richGridRenderer.content.lockupViewModel));
}

function ytContinuationToken(data) {
  const candidates = [];
  function countVideosDeep(value) {
    if (!value || typeof value !== "object") return 0;
    if (Array.isArray(value)) return value.reduce(function (sum, item) { return sum + countVideosDeep(item); }, 0);
    let count = ytIsVideoEntry(value) ? 1 : 0;
    Object.keys(value).forEach(function (key) { count += countVideosDeep(value[key]); });
    return count;
  }
  function inspectArray(items) {
    if (!Array.isArray(items) || !items.length) return;
    const token = ytFindContinuationTokenDeep(items[items.length - 1]);
    if (!token) return;
    let videos = 0;
    for (let i = 0; i < items.length; i++) videos += countVideosDeep(items[i]);
    candidates.push({ token: token, videos: videos, length: items.length });
  }
  function walk(value) {
    if (!value || typeof value !== "object") return;
    if (Array.isArray(value)) {
      inspectArray(value);
      value.forEach(walk);
      return;
    }
    Object.keys(value).forEach(function (key) {
      const child = value[key];
      if ((key === "continuationItems" || key === "contents") && Array.isArray(child)) inspectArray(child);
      walk(child);
    });
  }
  walk(data);
  if (candidates.length) {
    candidates.sort(function (a, b) {
      if (b.videos !== a.videos) return b.videos - a.videos;
      return b.length - a.length;
    });
    return candidates[0].token;
  }
  // Last-resort compatibility for response variants without an exposed
  // video-list array. Prefer explicit continuation item structures.
  return ytFindContinuationTokenDeep(data);
}

function ytLocalGet(key) {
  try { return local.get("youtube-vod", String(key)) || ""; }
  catch (_) { return ""; }
}

function ytLocalSet(key, value) {
  try { local.set("youtube-vod", String(key), String(value)); }
  catch (_) {}
}

function ytPage(data, page, list, scope, endpoint) {
  const token = ytContinuationToken(data);
  if (token) ytLocalSet(scope + ":" + (Number(page || 1) + 1), JSON.stringify({ token: token, endpoint: endpoint }));
  return JSON.stringify({
    page: Number(page || 1),
    pagecount: token ? 9999 : Number(page || 1),
    limit: list.length,
    total: token ? 999999 : list.length,
    list: list
  });
}

function ytContinuation(token) {
  return ytApi("browse", { continuation: token });
}

function ytCategoryData(tid, pg, extend) {
  const page = Math.max(1, Number(pg || 1));
  const extra = extend || {};
  const categoryEndpoint = (String(tid).indexOf("channel:") === 0 || String(tid).indexOf("playlist:") === 0) ? "browse" : "search";
  if (extra.continuation) return ytApi(categoryEndpoint, { continuation: extra.continuation });
  const saved = page > 1 ? ytLocalGet("category:" + tid + ":" + page) : "";
  if (saved) {
    try { const state = JSON.parse(saved); return ytApi(state.endpoint || "browse", { continuation: state.token }); } catch (_) {}
  }
  if (String(tid).indexOf("search:") === 0) {
    return ytApi("search", { query: String(tid).slice(7) });
  }
  if (String(tid).indexOf("channel:") === 0) {
    return ytApi("browse", { browseId: String(tid).slice(8) });
  }
  if (String(tid).indexOf("playlist:") === 0) {
    return ytApi("browse", { browseId: String(tid).slice(9) });
  }
  if (String(tid) === "trending") return ytApi("search", { query: "热门中文视频" });
  const categoryQueries = {
    music: "华语流行音乐 MV 中文歌曲",
    gaming: "中文游戏实况 游戏攻略",
    movies: "中文电影预告片",
    technology: "中文科技数码评测 科技新闻",
    sports: "中文体育赛事集锦 体育新闻",
    news: "中文新闻 最新消息",
    science: "中文科普 科学探索 太空",
    education: "中文教育知识讲解 科普纪录片",
    comedy: "中文搞笑短片 喜剧",
    travel: "中国旅行 旅游风景 中文旅行视频",
    food: "中文美食 烹饪教程",
    nature: "中文自然纪录片 野生动物",
    live: "中文直播",
    podcasts: "中文播客 访谈",
    animation: "中文动画 短片",
    shorts: "中文 Shorts 热门短视频",
    howto: "中文教程 技能教学"
  };
  return ytApi("search", { query: categoryQueries[String(tid)] || String(tid) });
}

async function init(ext) {
  ytBootstrap();
}

async function home(filter) {
  return JSON.stringify({
    class: [
      { type_id: "trending", type_name: "推荐" },
      { type_id: "music", type_name: "音乐" },
      { type_id: "gaming", type_name: "游戏" },
      { type_id: "technology", type_name: "科技" },
      { type_id: "sports", type_name: "体育" },
      { type_id: "news", type_name: "新闻" },
      { type_id: "science", type_name: "科学" },
      { type_id: "education", type_name: "教育" },
      { type_id: "comedy", type_name: "喜剧" },
      { type_id: "travel", type_name: "旅行" },
      { type_id: "food", type_name: "美食" },
      { type_id: "nature", type_name: "自然与动物" },
      { type_id: "live", type_name: "直播" },
      { type_id: "podcasts", type_name: "播客" },
      { type_id: "animation", type_name: "动画" },
      { type_id: "shorts", type_name: "Shorts" },
      { type_id: "howto", type_name: "教程" }
    ],
    filters: {}
  });
}

async function homeVod() {
  let data = null;
  let endpoint = "browse";
  let list = [];
  try {
    data = ytApi("browse", { browseId: "FEwhat_to_watch" });
    list = ytVideoList(data);
  } catch (_) {}
  if (!list.length) {
    try {
      endpoint = "search";
      data = ytApi("search", { query: "热门中文视频" });
      list = ytVideoList(data);
    } catch (_) {}
  }
  // The host seeds this as an unclassified home list. Save its continuation
  // under a stable nil-category scope so the host's next list page can resume it.
  return ytPage(data || {}, 1, list.slice(0, 30), "category:__home__", endpoint);
}

async function category(tid, pg, filter, extend) {
  const page = Math.max(1, Number(pg || 1));
  const rawTid = tid == null ? "" : String(tid);
  const isUnclassifiedHome = rawTid === "" || rawTid === "null" || rawTid === "undefined";
  const isTrending = rawTid === "trending";
  let data;
  let endpoint = "browse";
  let scope = "category:__home__";

  // The plugin's visible 推荐 category and the host's unclassified home
  // recommendation entry must resume the same YouTube home feed.
  if (isUnclassifiedHome || isTrending) {
    const saved = page > 1 ? ytLocalGet(scope + ":" + page) : "";
    if (extend && extend.continuation) {
      endpoint = extend.endpoint || "browse";
      data = ytApi(endpoint, { continuation: extend.continuation });
    } else if (saved) {
      try {
        const state = JSON.parse(saved);
        endpoint = state.endpoint || "browse";
        data = ytApi(endpoint, { continuation: state.token });
      } catch (_) {
        data = ytApi("browse", { browseId: "FEwhat_to_watch" });
        endpoint = "browse";
      }
    } else {
      data = ytApi("browse", { browseId: "FEwhat_to_watch" });
      endpoint = "browse";
      // Some YouTube sessions do not expose the home shelf to this client.
      // Keep the fallback on the same recommendation scope so page 2 resumes it.
      if (!ytVideoList(data).length) {
        data = ytApi("search", { query: "热门中文视频" });
        endpoint = "search";
      }
    }
  } else {
    data = ytCategoryData(tid, pg, extend);
    endpoint = (rawTid.indexOf("channel:") === 0 || rawTid.indexOf("playlist:") === 0) ? "browse" : "search";
    scope = "category:" + rawTid;
  }

  const list = ytVideoList(data);
  return ytPage(data, page, list, scope, endpoint);
}

async function search(wd, quick, pg) {
  const query = String(wd || "").trim();
  if (!query) return JSON.stringify({ list: [] });
  // Accept a pasted public YouTube playlist URL directly, without requiring
  // the user to prefix the query with "playlist:" or search by its title.
  const playlistUrlMatch = query.match(/[?&]list=([^&#]+)/i);
  if (playlistUrlMatch) {
    let playlistId = playlistUrlMatch[1];
    try { playlistId = decodeURIComponent(playlistId); } catch (_) {}
    playlistId = String(playlistId).trim();
    if (playlistId.indexOf("VL") === 0) playlistId = playlistId.slice(2);
    if (/^[A-Za-z0-9_-]+$/.test(playlistId)) {
      return JSON.stringify({ page: 1, pagecount: 1, limit: 1, total: 1, list: [{
        vod_id: "playlist:" + playlistId,
        vod_name: "打开 YouTube 播放列表",
        vod_pic: "",
        vod_remarks: "公开视频列表",
        vod_actor: "",
        vod_content: query
      }] });
    }
  }
  const page = Math.max(1, Number(pg || 1));
  const explicitKind = query.indexOf("channel:") === 0 ? "channel" : (query.indexOf("playlist:") === 0 ? "playlist" : "");
  const term = explicitKind ? query.slice(explicitKind.length + 1) : query;
  if (explicitKind) {
    const scope = "search:" + explicitKind + ":" + term;
    const saved = page > 1 ? ytLocalGet(scope + ":" + page) : "";
    const params = explicitKind === "channel" ? "EgIQAg==" : "EgIQAw==";
    let data;
    if (saved) {
      try { const state = JSON.parse(saved); data = ytApi("search", { continuation: state.token }); }
      catch (_) { data = ytApi("search", { query: term, params: params }); }
    } else data = ytApi("search", { query: term, params: params });
    const list = explicitKind === "channel" ? ytCollectionList(data, "channel") : ytPlaylistSearchList(data);
    return ytPage(data, page, list, scope, "search");
  }

  // Keep video and playlist continuation streams separate.
  const scope = "search:mixed:" + term;
  let state = null;
  if (page > 1) {
    const saved = ytLocalGet(scope + ":" + page);
    if (saved) { try { state = JSON.parse(saved); } catch (_) {} }
  }
  let videoData = null;
  let playlistData = null;
  if (state) {
    if (state.videoToken) { try { videoData = ytApi("search", { continuation: state.videoToken }); } catch (_) {} }
    if (state.playlistToken) { try { playlistData = ytApi("search", { continuation: state.playlistToken }); } catch (_) {} }
  } else {
    videoData = ytApi("search", { query: term });
    try { playlistData = ytApi("search", { query: term, params: "EgIQAw==" }); } catch (_) {}
  }
  let list = [];
  if (videoData) list = list.concat(ytVideoList(videoData));
  if (playlistData) list = list.concat(ytPlaylistSearchList(playlistData));
  const seen = {};
  list = list.filter(function (item) {
    if (!item || !item.vod_id || seen[item.vod_id]) return false;
    seen[item.vod_id] = true;
    return true;
  });
  const videoToken = videoData ? ytContinuationToken(videoData) : "";
  const playlistToken = playlistData ? ytContinuationToken(playlistData) : "";
  const hasMore = !!(videoToken || playlistToken);
  if (hasMore) ytLocalSet(scope + ":" + (page + 1), JSON.stringify({ videoToken: videoToken, playlistToken: playlistToken }));
  return JSON.stringify({ page: page, pagecount: hasMore ? 9999 : page,
    limit: list.length, total: hasMore ? 999999 : list.length, list: list });
}

function ytPlaylistMetadata(data) {
  const meta = ytFirst(data, function (x) { return x && x.playlistMetadataRenderer; });
  if (meta && meta.playlistMetadataRenderer) return meta.playlistMetadataRenderer;
  const header = ytFirst(data, function (x) { return x && x.playlistHeaderRenderer; });
  if (header && header.playlistHeaderRenderer) return header.playlistHeaderRenderer;
  const immersive = ytFirst(data, function (x) { return x && x.playlistHeaderViewModel; });
  return immersive && immersive.playlistHeaderViewModel || {};
}

function ytPlaylistDescription(data, metadata) {
  const direct = metadata && (metadata.description || metadata.descriptionText);
  if (direct) return ytText(direct);
  const header = ytFirst(data, function (x) {
    return x && x.description && (x.description.simpleText || x.description.runs);
  });
  return header ? ytText(header.description) : "";
}

function ytPlaylistTitle(data, metadata, fallback) {
  const title = ytText(metadata && (metadata.title || metadata.titleText)) ||
    ytText(metadata && metadata.titleViewModel && metadata.titleViewModel.title) ||
    ytText(metadata && metadata.title && metadata.title.content);
  if (title) return title;
  const header = ytFirst(data, function (x) {
    return x && x.playlistHeaderRenderer && x.playlistHeaderRenderer.title;
  });
  if (header) return ytText(header.playlistHeaderRenderer.title) || fallback;
  return fallback;
}

async function detail(id) {
  const identity = String(id || "").split("~")[0];
  if (identity.indexOf("channel:") === 0 || identity.indexOf("playlist:") === 0) {
    const kind = identity.indexOf("channel:") === 0 ? "channel" : "playlist";
    const rawId = identity.slice(kind.length + 1);
    // Reuse a recently completed playlist detail response so reopening a large
    // public playlist does not repeat every continuation request.
    if (kind === "playlist") {
      const cached = ytLocalGet("playlist-detail:" + rawId);
      if (cached) {
        try {
          const entry = JSON.parse(cached);
          if (entry && entry.savedAt && Date.now() - entry.savedAt < 24 * 60 * 60 * 1000 &&
              entry.result && typeof entry.result === "string") return entry.result;
        } catch (_) {}
      }
    }
    const browseId = kind === "playlist" && rawId.indexOf("VL") !== 0 ? "VL" + rawId : rawId;
    let data = ytApi("browse", { browseId: browseId });
    let videos = ytVideoList(data);
    let title = kind === "playlist" ? "" : "";
    let description = "";
    if (kind === "playlist") {
      const metadata = ytPlaylistMetadata(data);
      title = ytPlaylistTitle(data, metadata, "YouTube playlist");
      description = ytPlaylistDescription(data, metadata);
      // A playlist detail page is a continuation-backed list. Fetch every
      // available page instead of silently truncating at the first 100 items.
      const seenVideo = {};
      videos = videos.filter(function (v) {
        if (!v || !v.vod_id || seenVideo[v.vod_id]) return false;
        seenVideo[v.vod_id] = true;
        return true;
      });
      let token = ytContinuationToken(data);
      const seenTokens = {};
      let pageGuard = 0;
      while (token && !seenTokens[token] && pageGuard < 200) {
        seenTokens[token] = true;
        pageGuard++;
        let next;
        try { next = ytApi("browse", { continuation: token }); }
        catch (_) { break; }
        const nextVideos = ytVideoList(next);
        nextVideos.forEach(function (v) {
          if (v && v.vod_id && !seenVideo[v.vod_id]) {
            seenVideo[v.vod_id] = true;
            videos.push(v);
          }
        });
        const nextToken = ytContinuationToken(next);
        if (!nextToken || nextToken === token) break;
        token = nextToken;
      }
    } else {
      const titleNode = ytFirst(data, function (x) { return x && x.title && (x.title.simpleText || x.title.runs); });
      title = titleNode ? ytText(titleNode.title) : "YouTube channel";
      const metadataNode = ytFirst(data, function (x) { return x && x.description && (x.description.simpleText || x.description.runs); });
      description = metadataNode ? ytText(metadataNode.description) : "";
      videos = videos.slice(0, 100);
    }
    // Add a dedicated random-play entry at the top of the episode list.
    // The random target is selected from the complete playlist, not just page 1.
    const playEntries = [];
    if (kind === "playlist" && videos.length) {
      const randomIndex = Math.floor(Math.random() * videos.length);
      const randomVideo = videos[randomIndex];
      playEntries.push("🎲 随机播放$" + randomVideo.vod_id);
    }
    videos.forEach(function (v) {
      playEntries.push(v.vod_name.replace(/[$#]/g, " ") + "$" + v.vod_id);
    });
    const playUrl = playEntries.join("#");
    const result = JSON.stringify({ list: [{
      vod_id: identity, vod_name: title || (kind === "playlist" ? "YouTube playlist" : "YouTube channel"),
      vod_pic: videos.length ? videos[0].vod_pic : "",
      vod_content: description,
      vod_play_from: "YouTube", vod_play_url: playUrl
    }] });
    if (kind === "playlist" && videos.length) {
      // Keep the cache bounded; very large playlist payloads are rebuilt.
      if (result.length < 1800000) {
        ytLocalSet("playlist-detail:" + rawId, JSON.stringify({ savedAt: Date.now(), result: result }));
      }
    }
    return result;
  }
  const videoId = identity;
  if (!/^[A-Za-z0-9_-]{11}$/.test(videoId)) throw new Error("Invalid YouTube video ID");
  const data = ytPlayer(videoId);
  const details = data.videoDetails || {};
  const status = data.playabilityStatus || {};
  const title = details.title || "YouTube video";
  const thumbnail = ytThumb(data, videoId);
  const duration = Number(details.lengthSeconds || 0);
  const description = details.shortDescription || "";
  return JSON.stringify({
    list: [{
      vod_id: videoId, vod_name: title, vod_pic: thumbnail,
      vod_remarks: duration ? (Math.floor(duration / 60) + ":" + String(duration % 60).padStart(2, "0")) : "",
      vod_content: description, vod_actor: details.author || "", vod_director: "",
      vod_play_from: "YouTube", vod_play_url: "播放视频$" + videoId,
      vod_tag: status.status === "OK" ? "可播放" : (status.reason || status.status || "待解析")
    }]
  });
}

function ytChooseDirect(data) {
  const streaming = data && data.streamingData || {};
  const formats = (streaming.formats || []).concat(streaming.adaptiveFormats || []);
  const candidates = formats.filter(function (f) {
    return f && typeof f.url === "string" && /^https?:\/\//i.test(f.url) &&
      String(f.mimeType || "").indexOf("video/mp4") === 0 &&
      /mp4a/.test(String(f.mimeType || ""));
  });
  candidates.sort(function (a, b) {
    return Number(b.height || 0) - Number(a.height || 0) || Number(b.bitrate || 0) - Number(a.bitrate || 0);
  });
  if (candidates.length) return candidates[0].url;
  if (streaming.hlsManifestUrl && /^https?:\/\//i.test(streaming.hlsManifestUrl)) return streaming.hlsManifestUrl;
  return "";
}

async function play(flag, id, flags) {
  const videoId = String(id || "").split("~")[0];
  if (!/^[A-Za-z0-9_-]{11}$/.test(videoId)) throw new Error("Invalid YouTube video ID");
  let failures = [];
  try {
    const data = ytPlayer(videoId);
    const url = ytChooseDirect(data);
    if (url) return JSON.stringify({ parse: 0, url: url, header: {
      "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
      "Referer": YT_ORIGIN + "/"
    }});
    const streaming = data.streamingData || {};
    if (streaming.hlsManifestUrl) {
      return JSON.stringify({ parse: 0, url: streaming.hlsManifestUrl, header: {
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        "Referer": YT_ORIGIN + "/"
      }});
    }
    throw new Error("VISIONOS returned no direct MP4 or HLS manifest");
  } catch (error) {
    failures.push("VISIONOS: " + String(error && error.message || error));
  }
  throw new Error("YouTube 播放解析失败（采用已验证的 VISIONOS Player 请求）。" + failures.join(" | "));
}


export default { init: init, home: home, homeVod: homeVod, category: category, detail: detail, search: search, play: play };
