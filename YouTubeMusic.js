/*!
 * @name YouTube Music
 * @description YouTube Music search, charts and direct audio stream resolver.
 * @version 1.2.5
 * @author Aloha
 *
 * Listenify / XPTV music-extension format used by Yingxia (tvbox-silicon).
 * This script only returns direct audio URLs supplied by YouTube's player API.
 * It does not fabricate URLs or attempt to bypass signature challenges.
 */

const YTM_ORIGIN = "https://music.youtube.com";
const YTM_CLIENT_NAME = "WEB_REMIX";
var YTM_LAST_API_STATUS = 0;
var YTM_LAST_API_ENDPOINT = "";
var YTM_LAST_RENDERER_COUNT = 0;

function ytmText(value) {
  if (value == null) return "";
  if (typeof value === "string") return value;
  if (Array.isArray(value)) return value.map(ytmText).join("");
  if (typeof value === "object") {
    if (value.simpleText) return value.simpleText;
    if (Array.isArray(value.runs)) return value.runs.map(function (x) { return x.text || ""; }).join("");
  }
  return "";
}

function ytmWalk(value, predicate, out) {
  out = out || [];
  if (!value || typeof value !== "object") return out;
  if (predicate(value)) out.push(value);
  if (Array.isArray(value)) {
    value.forEach(function (item) { ytmWalk(item, predicate, out); });
  } else {
    Object.keys(value).forEach(function (key) { ytmWalk(value[key], predicate, out); });
  }
  return out;
}

function ytmFirst(value, predicate) {
  var found = ytmWalk(value, predicate, []);
  return found.length ? found[0] : null;
}

function ytmThumbnail(item) {
  var candidates = [];
  function add(list) {
    if (!Array.isArray(list)) return;
    list.forEach(function (entry) {
      if (entry && typeof entry.url === "string" && /^https?:\/\//i.test(entry.url)) {
        candidates.push({ url: entry.url, width: Number(entry.width || 0), height: Number(entry.height || 0) });
      }
    });
  }
  ytmWalk(item, function (x) {
    if (!x || typeof x !== "object") return false;
    add(x.thumbnails);
    add(x.sources);
    if (x.image && typeof x.image === "object") {
      add(x.image.sources);
      add(x.image.thumbnails);
    }
    if (x.thumbnailViewModel && x.thumbnailViewModel.image) {
      add(x.thumbnailViewModel.image.sources);
    }
    return false;
  }, []);
  if (!candidates.length) return "";
  candidates.sort(function (a, b) {
    var aa = a.width * a.height, bb = b.width * b.height;
    return bb - aa;
  });
  return candidates[0].url;
}

function ytmDuration(item) {
  var matches = ytmWalk(item, function (x) {
    return x && typeof x.text === "string" && /^\d{1,2}:\d{2}(:\d{2})?$/.test(x.text);
  }, []);
  return matches.length ? matches[matches.length - 1].text : "";
}

function ytmVideoId(item) {
  var node = ytmFirst(item, function (x) {
    return x && x.watchEndpoint && x.watchEndpoint.videoId;
  });
  if (node) return node.watchEndpoint.videoId;
  node = ytmFirst(item, function (x) {
    return x && x.playlistItemData && x.playlistItemData.videoId;
  });
  if (node) return node.playlistItemData.videoId;
  node = ytmFirst(item, function (x) {
    return x && x.navigationEndpoint && x.navigationEndpoint.watchEndpoint &&
      x.navigationEndpoint.watchEndpoint.videoId;
  });
  if (node) return node.navigationEndpoint.watchEndpoint.videoId;
  node = ytmFirst(item, function (x) {
    return x && typeof x.videoId === "string" && /^[A-Za-z0-9_-]{11}$/.test(x.videoId);
  });
  return node ? node.videoId : "";
}

function ytmBrowseId(item) {
  var node = ytmFirst(item, function (x) {
    return x && x.browseEndpoint && x.browseEndpoint.browseId;
  });
  if (node) return node.browseEndpoint.browseId;

  node = ytmFirst(item, function (x) {
    return x && x.playlistId && typeof x.playlistId === "string";
  });
  if (node) {
    var directPlaylistId = node.playlistId;
    return directPlaylistId.indexOf("VL") === 0 ? directPlaylistId : "VL" + directPlaylistId;
  }

  node = ytmFirst(item, function (x) {
    return x && x.watchPlaylistEndpoint && x.watchPlaylistEndpoint.playlistId;
  });
  if (node) {
    var playlistId = node.watchPlaylistEndpoint.playlistId;
    return playlistId.indexOf("VL") === 0 ? playlistId : "VL" + playlistId;
  }

  node = ytmFirst(item, function (x) {
    return x && x.watchEndpoint && x.watchEndpoint.playlistId;
  });
  if (node) {
    var watchPlaylistId = node.watchEndpoint.playlistId;
    return watchPlaylistId.indexOf("VL") === 0 ? watchPlaylistId : "VL" + watchPlaylistId;
  }
  return "";
}

function ytmRenderers(data) {
  return ytmWalk(data, function (x) {
    return x && (x.musicResponsiveListItemRenderer ||
      x.musicTwoRowItemRenderer || x.musicMultiRowListItemRenderer);
  }, []).map(function (x) {
    return x.musicResponsiveListItemRenderer ||
      x.musicTwoRowItemRenderer || x.musicMultiRowListItemRenderer;
  });
}

function ytmColumnValues(item) {
  var columns = item && item.flexColumns;
  if (!Array.isArray(columns)) return [];
  return columns.map(function (column) {
    var renderer = column && column.musicResponsiveListItemFlexColumnRenderer;
    return renderer ? ytmText(renderer.text) : "";
  }).filter(Boolean);
}

function ytmTitle(item) {
  var values = ytmColumnValues(item);
  if (values.length && values[0]) return values[0];
  var node = ytmFirst(item, function (x) {
    return x && x.title && (x.title.runs || x.title.simpleText);
  });
  return node ? ytmText(node.title) : "";
}

function ytmMetadata(item) {
  var values = ytmColumnValues(item);
  var secondary = values.length > 1 ? values[1] : "";
  var parts = secondary.split(/\s*[•·]\s*/).map(function (part) { return part.trim(); }).filter(Boolean);
  return {
    artist: parts.length ? parts[0] : secondary,
    album: parts.length > 1 && !/^\d{1,2}:\d{2}(?::\d{2})?$/.test(parts[1]) ? parts[1] : ""
  };
}

function ytmArtist(item) {
  return ytmMetadata(item).artist;
}

function ytmSong(item) {
  var name = ytmTitle(item);
  var videoId = ytmVideoId(item);
  if (!name || !videoId) return null;
  var durationText = ytmDuration(item);
  var durationParts = durationText ? durationText.split(":").map(Number) : [];
  var duration = 0;
  if (durationParts.length === 2) duration = durationParts[0] * 60 + durationParts[1];
  if (durationParts.length === 3) duration = durationParts[0] * 3600 + durationParts[1] * 60 + durationParts[2];
  var metadata = ytmMetadata(item);
  return {
    id: videoId, name: name, title: name,
    artist: { name: metadata.artist },
    album: metadata.album ? { name: metadata.album } : undefined,
    duration: duration, cover: ytmThumbnail(item) || ("https://i.ytimg.com/vi/" + videoId + "/hqdefault.jpg"),
    ext: { videoId: videoId, albumName: metadata.album }
  };
}

function ytmCollection(item, kind) {
  var name = ytmTitle(item);
  var browseId = ytmBrowseId(item);
  if (!name || !browseId) return null;
  return {
    id: browseId,
    name: name,
    title: name,
    cover: ytmThumbnail(item),
    desc: "YouTube Music",
    ext: { browseId: browseId, kind: kind }
  };
}

function ytmSearchFilter(type) {
  if (type === "song") return "EgWKAQIIAWoKEAkQBRAKEAMQBA==";
  if (type === "album") return "EgWKAQIYAWoKEAkQChAFEAMQBA==";
  if (type === "artist") return "EgWKAQIgAWoKEAkQChAFEAMQBA==";
  if (type === "playlist") return "EgWKAQIoAWoKEAkQChAFEAMQBA==";
  return "";
}

function ytmResponseText(response) {
  if (!response) return "";
  if (typeof response === "string") return response;
  if (typeof response.data === "string") return response.data;
  if (typeof response.body === "string") return response.body;
  return "";
}

async function ytmBootstrap() {
  var cached = $cache.get("ytm.bootstrap");
  if (cached && cached.key && cached.clientVersion) return cached;
  var result = { key: "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8", clientVersion: "1.20260707.12.00", signatureTimestamp: 0 };
  try {
    var response = await $fetch.get(YTM_ORIGIN + "/", { headers: { "User-Agent": "Mozilla/5.0", "Accept-Language": "en-US,en;q=0.9" } });
    var html = ytmResponseText(response);
    var keyMatch = html.match(/"INNERTUBE_API_KEY"\s*:\s*"([^"]+)"/) || html.match(/"innertubeApiKey"\s*:\s*"([^"]+)"/);
    var versionMatch = html.match(/"INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)"/) || html.match(/"INNERTUBE_CONTEXT_CLIENT_VERSION"\s*:\s*"([^"]+)"/) || html.match(/"clientVersion"\s*:\s*"([^"]+)"/);
    var stsMatch = html.match(/"signatureTimestamp"\s*:\s*(\d+)/);
    if (keyMatch) result.key = keyMatch[1];
    if (versionMatch && /^\d+(?:\.\d+)+$/.test(versionMatch[1])) result.clientVersion = versionMatch[1];
    if (stsMatch) result.signatureTimestamp = Number(stsMatch[1]);
  } catch (error) { $print("YTM homepage bootstrap unavailable; using official client defaults: " + String(error && error.message || error).slice(0, 160)); }
  $cache.set("ytm.bootstrap", result);
  return result;
}
async function ytmApi(endpoint, payload) {
  var boot = await ytmBootstrap();
  var body = {
    context: {
      client: {
        clientName: YTM_CLIENT_NAME,
        clientVersion: boot.clientVersion,
        hl: "en",
        gl: "US"
      }
    }
  };
  Object.keys(payload || {}).forEach(function (key) { body[key] = payload[key]; });

  var response = await $fetch.post(
    YTM_ORIGIN + "/youtubei/v1/" + endpoint + "?key=" + encodeURIComponent(boot.key) + "&prettyPrint=false",
    body,
    { headers: { "Content-Type": "application/json", "User-Agent": "Mozilla/5.0", "Origin": YTM_ORIGIN, "Referer": YTM_ORIGIN + "/", "X-YouTube-Client-Name": "67", "X-YouTube-Client-Version": boot.clientVersion } }
  );
  var text = ytmResponseText(response);
  var status = Number(response && (response.statusCode || response.status) || 0);
  YTM_LAST_API_STATUS = status;
  YTM_LAST_API_ENDPOINT = endpoint;
  if (!text) throw new Error("YouTube Music " + endpoint + " 返回空响应（HTTP " + (status || "未知") + "）。");
  var parsed;
  try {
    parsed = JSON.parse(text);
  } catch (_) {
    throw new Error("YouTube Music " + endpoint + " 返回非 JSON 数据（HTTP " + (status || "未知") + "）。");
  }
  if (status && (status < 200 || status >= 300)) {
    var apiMessage = parsed && parsed.error && parsed.error.message;
    throw new Error("YouTube Music " + endpoint + " 请求失败（HTTP " + status + "）" + (apiMessage ? "：" + String(apiMessage).slice(0, 160) : "。"));
  }
  if (parsed && parsed.error) {
    throw new Error("YouTube Music " + endpoint + " API 错误：" + String(parsed.error.message || "未知错误").slice(0, 160));
  }
  return parsed;
}

async function ytmPlayerWithClient(videoId, client) {
  var boot = await ytmBootstrap();
  var clientContext = {
    clientName: client.name,
    clientVersion: client.version,
    hl: "en",
    gl: "US"
  };
  if (client.osName) clientContext.osName = client.osName;
  if (client.osVersion) clientContext.osVersion = client.osVersion;
  if (client.androidSdkVersion) clientContext.androidSdkVersion = client.androidSdkVersion;
  if (client.deviceMake) clientContext.deviceMake = client.deviceMake;
  if (client.deviceModel) clientContext.deviceModel = client.deviceModel;
  var body = {
    context: { client: clientContext },
    videoId: videoId,
    contentCheckOk: true,
    racyCheckOk: true
  };
  // Newer player clients can require the page's signature timestamp.
  if (boot.signatureTimestamp > 0) {
    body.playbackContext = {
      contentPlaybackContext: { signatureTimestamp: boot.signatureTimestamp }
    };
  }
  var response = await $fetch.post(
    "https://www.youtube.com/youtubei/v1/player?key=" + encodeURIComponent(boot.key) + "&prettyPrint=false",
    body,
    { headers: {
      "Content-Type": "application/json",
      "User-Agent": client.ua,
      "Origin": "https://www.youtube.com",
      "Referer": "https://www.youtube.com/",
      "X-YouTube-Client-Name": String(client.id),
      "X-YouTube-Client-Version": client.version
    } }
  );
  var responseText = ytmResponseText(response);
  var status = Number(response && (response.statusCode || response.status) || 0);
  if (!responseText) throw new Error(client.name + " player 返回空响应（HTTP " + (status || "未知") + "）。");
  var data;
  try { data = JSON.parse(responseText); }
  catch (_) { throw new Error(client.name + " player 返回非 JSON 数据（HTTP " + (status || "未知") + "）。"); }
  if (status && (status < 200 || status >= 300)) {
    var message = data && data.error && data.error.message;
    throw new Error(client.name + " player 请求失败（HTTP " + status + "）" + (message ? "：" + String(message).slice(0, 120) : "。"));
  }
  return data;
}

async function ytmSearch(query, type, unfiltered) {
  var payload = { query: query };
  var filter = !unfiltered ? ytmSearchFilter(type) : "";
  if (filter) payload.params = filter;
  var data = await ytmApi("search", payload);
  var renderers = ytmRenderers(data);
  YTM_LAST_RENDERER_COUNT = renderers.length;
  return renderers.map(function (item) {
    return type === "song" ? ytmSong(item) : ytmCollection(item, type || "playlist");
  }).filter(Boolean);
}

async function ytmSearchSongs(query) {
  // Music's WEB_REMIX filter has changed occasionally. Retry without params,
  // then with a broader phrase, instead of silently returning an empty shelf.
  var songs = await ytmSearch(query, "song", false);
  if (!songs.length) songs = await ytmSearch(query, "song", true);
  if (!songs.length && query !== "popular songs") {
    songs = await ytmSearch("popular songs", "song", true);
  }
  if (!songs.length) {
    throw new Error("YouTube Music 没有解析到歌曲；最近请求=" + (YTM_LAST_API_ENDPOINT || "search") +
      "，HTTP=" + (YTM_LAST_API_STATUS || "未知") + "，识别到的结果行=" + YTM_LAST_RENDERER_COUNT +
      "。这表示搜索响应结构或访问权限与当前解析器不匹配。");
  }
  return songs;
}


function ytmParseInitialData(html) {
  var markers = ["ytInitialData", "var ytInitialData", "window[\"ytInitialData\"]"];
  for (var m = 0; m < markers.length; m++) {
    var markerIndex = html.indexOf(markers[m]);
    if (markerIndex < 0) continue;
    var start = html.indexOf("{", markerIndex + markers[m].length);
    if (start < 0) continue;
    var depth = 0, inString = false, escaped = false;
    for (var i = start; i < html.length; i++) {
      var ch = html.charAt(i);
      if (inString) {
        if (escaped) escaped = false;
        else if (ch === "\\") escaped = true;
        else if (ch === '"') inString = false;
        continue;
      }
      if (ch === '"') inString = true;
      else if (ch === "{") depth++;
      else if (ch === "}") {
        depth--;
        if (depth === 0) {
          try { return JSON.parse(html.slice(start, i + 1)); } catch (_) { break; }
        }
      }
    }
  }
  return null;
}

function ytmPlaylistTitle(item) {
  var title = ytmText(item && item.title);
  if (title) return title;
  var model = item && item.metadata && item.metadata.lockupMetadataViewModel;
  if (model && model.title) {
    if (model.title.content) return model.title.content;
    title = ytmText(model.title);
    if (title) return title;
  }
  var overlay = item && item.overlay && item.overlay.musicItemThumbnailOverlayRenderer;
  if (overlay && overlay.content && overlay.content.musicPlayButtonRenderer) {
    var text = ytmFirst(overlay, function (x) { return x && x.text; });
    if (text) return ytmText(text);
  }
  return "";
}

function ytmPlaylistId(item) {
  if (!item) return "";
  if (item.playlistId) return item.playlistId;
  if (item.contentId && /^(PL|VL|OLAK5uy_|RD)/.test(item.contentId)) return item.contentId;
  var endpoint = item.navigationEndpoint || {};
  var watch = endpoint.watchEndpoint || {};
  if (watch.playlistId) return watch.playlistId;
  var browse = endpoint.browseEndpoint || {};
  if (browse.browseId && /^(VL|PL|OLAK5uy_|RD)/.test(browse.browseId)) return browse.browseId;
  var nested = item.renderer && (item.renderer.gridPlaylistRenderer || item.renderer.playlistRenderer);
  if (nested) return ytmPlaylistId(nested);
  return "";
}

async function ytmChannelPlaylists() {
  var urls = [
    "https://www.youtube.com/@cjjackhu/playlists",
    "https://music.youtube.com/@cjjackhu"
  ];
  var lastError = "";
  var all = [];
  var seen = {};
  for (var u = 0; u < urls.length; u++) {
    try {
      var response = await $fetch.get(urls[u], {
        headers: {
          "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36",
          "Accept-Language": "en-US,en;q=0.9"
        }
      });
      var html = ytmResponseText(response);
      var status = Number(response && (response.statusCode || response.status) || 0);
      if (!html || (status && (status < 200 || status >= 300))) {
        lastError = "频道页面请求失败 HTTP " + (status || "未知");
        continue;
      }
      var data = ytmParseInitialData(html);
      if (!data) {
        lastError = "频道页面没有可解析的初始化数据";
        continue;
      }
      var candidates = ytmWalk(data, function (x) {
        return x && typeof x === "object" && (
          x.playlistId || x.contentId || x.gridPlaylistRenderer || x.playlistRenderer
        );
      }, []);
      candidates.forEach(function (wrapper) {
        var item = wrapper.gridPlaylistRenderer || wrapper.playlistRenderer || wrapper;
        var playlistId = ytmPlaylistId(item);
        var title = ytmPlaylistTitle(item);
        if (!playlistId || !title || seen[playlistId]) return;
        seen[playlistId] = true;
        var cover = ytmThumbnail(item);
        if (!cover) {
          var firstVideo = ytmVideoId(item);
          if (firstVideo) cover = "https://i.ytimg.com/vi/" + firstVideo + "/hqdefault.jpg";
        }
        var count = ytmText(item.videoCountText || item.videoCountShortText);
        all.push({
          id: playlistId.indexOf("VL") === 0 ? playlistId : "VL" + playlistId,
          name: title,
          title: title,
          cover: cover,
          desc: count ? count + " · CJ Jack Hu" : "CJ Jack Hu · YouTube 公开播放列表",
          ext: { browseId: playlistId.indexOf("VL") === 0 ? playlistId : "VL" + playlistId, kind: "playlist", owner: "cjjackhu" }
        });
      });
      if (all.length) break;
      lastError = "已读取页面，但当前页面布局中没有识别到播放列表项目";
    } catch (error) {
      lastError = String(error && error.message || error).slice(0, 140);
    }
  }
  if (!all.length) {
    throw new Error("CJ Jack Hu 公开播放列表解析失败：" + (lastError || "没有找到可见播放列表项目") +
      "。已尝试 YouTube 与 YouTube Music 两个公开页面。");
  }
  return all;
}

async function getConfig() {
  return jsonify({
    ver: 1,
    name: "YouTube Music",
    tabLibrary: {
      name: "YouTube Music",
      groups: [
        { name: "热门歌曲", type: "playlist", ext: { localHome: true } },
        { name: "CJ Jack Hu 播放列表", type: "playlist", ext: { channelPlaylists: true } }
      ]
    }
  });
}

async function search(ext) {
  var args = argsify(ext);
  var query = args.text || args.query || args.keyword || "";
  var type = args.type || "song";
  if (!query) return jsonify({ list: [] });
  return jsonify({ list: await ytmSearch(query, type) });
}

function ytmDiagnosticList(error) {
  var message = error && error.message ? error.message : String(error || "未知错误");
  message = message.slice(0, 220);
  return jsonify({
    list: [{
      id: "ytm-diagnostic",
      name: "YouTube Music 加载诊断：" + message,
      title: "YouTube Music 加载诊断：" + message,
      artist: { name: "请将此行错误文字反馈给扩展开发者" },
      duration: 0,
      cover: "https://music.youtube.com/img/favicon_144.png",
      ext: { diagnostic: true }
    }]
  });
}

async function getSongs(ext) {
  var args = argsify(ext);
  var nested = args.ext && typeof args.ext === "object" ? args.ext : {};
  var query = args.query || nested.query || "";
  try {
    if (query) {
      var songs = await ytmSearchSongs(query);
      return jsonify({ list: songs });
    }
    var browseId = args.browseId || nested.browseId;
    if (!browseId) return jsonify({ list: [] });
    var data = await ytmApi("browse", { browseId: browseId });
    var tracks = ytmRenderers(data).map(ytmSong).filter(Boolean);
    if (!tracks.length) throw new Error("browse 响应中没有识别到歌曲行；HTTP=" + (YTM_LAST_API_STATUS || "未知"));
    return jsonify({ list: tracks });
  } catch (error) {
    return ytmDiagnosticList(error);
  }
}

async function getPlaylists(ext) {
  var args = argsify(ext);
  var nested = args.ext && typeof args.ext === "object" ? args.ext : {};
  if (args.localHome || nested.localHome) {
    return jsonify({
      list: [{
        id: "ytm-home-top-songs",
        name: "YouTube Music 热门歌曲",
        title: "YouTube Music 热门歌曲",
        cover: "https://music.youtube.com/img/favicon_144.png",
        desc: "点击后加载 YouTube Music 热门歌曲",
        ext: { query: "Top songs", kind: "song" }
      }]
    });
  }
  if (args.channelPlaylists || nested.channelPlaylists) {
    try {
      return jsonify({ list: await ytmChannelPlaylists() });
    } catch (error) {
      return ytmDiagnosticList(error);
    }
  }
  var browseId = args.browseId || nested.browseId;
  if (browseId) {
    var data = await ytmApi("browse", { browseId: browseId });
    var collections = ytmRenderers(data).map(function (item) {
      return ytmCollection(item, "playlist");
    }).filter(Boolean);
    return jsonify({ list: collections });
  }
  var query = args.text || args.query || args.keyword || "";
  if (!query) return jsonify({ list: [] });
  return jsonify({ list: await ytmSearch(query, "playlist") });
}

async function getAlbums(ext) {
  var args = argsify(ext);
  return jsonify({ list: await ytmSearch(args.text || args.query || "", "album") });
}

async function getArtists(ext) {
  var args = argsify(ext);
  return jsonify({ list: await ytmSearch(args.text || args.query || "", "artist") });
}

async function getSongInfo(ext) {
  var args = argsify(ext);
  var nested = args.ext && typeof args.ext === "object" ? args.ext : {};
  var videoId = args.videoId || args.id || nested.videoId || nested.id ||
    (typeof ext === "string" && /^[A-Za-z0-9_-]{11}$/.test(ext) ? ext : "");
  if (!videoId) throw new Error("缺少歌曲 videoId（扩展收到的字段：" + Object.keys(args).join(",").slice(0, 100) + "）。");

  // Try several official YouTube player clients. Different tracks are exposed
  // to different clients; none of these requests uses an LX Music source.
  var clients = [
    // YouTube Producer iOS client is documented to expose H.264 / mp4a formats
    // without the ordinary web JS-player signature path. Prefer it for native iOS playback.
    { name: "IOS_PRODUCER", version: "0.147.945", id: 92,
      ua: "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
      osName: "iPhone", osVersion: "18.3.2", deviceMake: "Apple", deviceModel: "iPhone16,2" },
    // TV clients are tried first: they commonly expose ready-to-play HTTPS
    // audio URLs without the web GVS proof-of-origin token requirement.
    { name: "TVHTML5", version: "7.20260707.07.00", id: 7,
      ua: "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)" },
    { name: "TVHTML5_SAMSUNG", version: "5.20260707", id: 7,
      ua: "Mozilla/5.0 (SMART-TV; Linux; Tizen 2.4.0) AppleWebKit/538.1 (KHTML, like Gecko) Version/2.4.0 TV Safari/538.1",
      osName: "Tizen", osVersion: "2.4.0" },
    { name: "TVHTML5_SIMPLY", version: "1.0", id: 75,
      ua: "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version" },
    { name: "WEB_REMIX", version: (await ytmBootstrap()).clientVersion, id: 67,
      ua: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" },
    { name: "WEB", version: "2.20260708.00.00", id: 1,
      ua: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" },
    { name: "ANDROID", version: "21.26.364", id: 3,
      ua: "com.google.android.youtube/21.26.364 (Linux; U; Android 11) gzip",
      osName: "Android", osVersion: "11", androidSdkVersion: 30 },
    { name: "IOS", version: "21.26.4", id: 5,
      ua: "com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
      osName: "iPhone", osVersion: "18.3.2" }
  ];

  var requests = await Promise.all(clients.map(async function (client) {
    try {
      var data = await ytmPlayerWithClient(videoId, client);
      var playability = data && data.playabilityStatus || {};
      if (playability.status && playability.status !== "OK") {
        return { client: client, error: playability.status +
          (playability.reason ? " (" + String(playability.reason).slice(0, 90) + ")" : "") };
      }
      var streaming = data && data.streamingData || {};
      var formats = (streaming.adaptiveFormats || []).concat(streaming.formats || []);
      // Listenify's native iOS playback probe can inspect MP4/AAC, but WebM/Opus
      // is not an interchangeable container and commonly fails AVFoundation.
      // Only expose direct MP4/AAC audio; never hand WebM to the host.
      var audio = formats.filter(function (format) {
        return format && format.url && /^https?:\/\//i.test(format.url) &&
          format.mimeType && /^audio\/mp4\s*(;|$)/i.test(format.mimeType) &&
          /mp4a/i.test(format.mimeType);
      }).sort(function (a, b) {
        return (b.bitrate || 0) - (a.bitrate || 0);
      });
      if (audio.length) return { client: client, format: audio[0] };
      var cipherCount = formats.filter(function (format) {
        return format && (format.signatureCipher || format.cipher);
      }).length;
      var audioTypes = formats.filter(function (format) {
        return format && format.mimeType && /^audio\//i.test(format.mimeType);
      }).map(function (format) { return String(format.mimeType).slice(0, 90); });
      return { client: client, hls: streaming.hlsManifestUrl || "", count: formats.length,
        cipherCount: cipherCount, audioTypes: audioTypes.slice(0, 8),
        error: "没有 iOS 兼容的直接 MP4/AAC 音频 URL（formats=" + formats.length + "，cipher=" + cipherCount +
          "，audio=" + audioTypes.slice(0, 4).join(",") +
          "，playability=" + (playability.status || "未知") + "）" };
    } catch (error) {
      return { client: client, error: String(error && error.message || error).slice(0, 110) };
    }
  }));

  // Prefer a direct audio URL; these are short-lived and should be played promptly.
  for (var i = 0; i < requests.length; i++) {
    var result = requests[i];
    if (result.format) {
      YTM_LAST_API_ENDPOINT = "player/" + result.client.name;
      return jsonify({
        urls: [result.format.url],
        headers: [{
          "User-Agent": result.client.ua,
          "Origin": "https://www.youtube.com",
          "Referer": "https://www.youtube.com/"
        }]
      });
    }
  }

  // Do not return HLS manifests as audio URLs. Listenify probes extension streams
  // before playback and its music probe expects a directly sniffable audio resource;
  // an .m3u8 playlist is not an audio file and is rejected as unrecognized content.
  var hlsClients = requests.filter(function (item) { return !!item.hls; })
    .map(function (item) { return item.client.name; });

  var failures = requests.map(function (item) {
    return item.client.name + ": " + (item.error || "无可用流");
  });
  throw new Error("YouTube Music 没有返回可供 Listenify 预检的直接 MP4/AAC 音频地址。" +
    (hlsClients.length ? "检测到 HLS 清单（" + hlsClients.join(",") + "），但它不是可直接探测的音频文件，已拒绝返回。" : "") +
    " 其他客户端：" + failures.join("；") +
    "。若所有客户端均无直链，通常是 YouTube 要求 PO Token 或签名解密。");
}
