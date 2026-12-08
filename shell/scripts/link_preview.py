#!/usr/bin/env python3
import ipaddress
import json
import re
import socket
import sys
import urllib.error
import urllib.request
from html.parser import HTMLParser
from urllib.parse import quote, urljoin, urlparse


def _is_blocked_ip(ip):
    try:
        addr = ipaddress.ip_address(ip)
    except ValueError:
        return True
    if addr.version == 6 and addr.ipv4_mapped is not None:
        addr = addr.ipv4_mapped
    return (
        addr.is_private
        or addr.is_loopback
        or addr.is_link_local
        or addr.is_reserved
        or addr.is_multicast
        or addr.is_unspecified
    )


def _resolves_public(hostname):
    if not hostname:
        return False
    try:
        infos = socket.getaddrinfo(hostname, None)
    except OSError:
        return False
    if not infos:
        return False
    return all(not _is_blocked_ip(info[4][0]) for info in infos)


class _SafeRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        parsed = urlparse(newurl)
        if parsed.scheme not in ("http", "https") or not _resolves_public(parsed.hostname):
            return None
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def extract_youtube_id(url):
    patterns = [
        r"(?:youtube\.com\/watch\?v=|youtu\.be\/)([a-zA-Z0-9_-]{11})",
        r"youtube\.com\/embed\/([a-zA-Z0-9_-]{11})",
        r"youtube\.com\/v\/([a-zA-Z0-9_-]{11})",
        r"youtube\.com\/shorts\/([a-zA-Z0-9_-]{11})",
    ]

    for pattern in patterns:
        match = re.search(pattern, url)
        if match:
            return match.group(1)
    return None


def fetch_youtube_metadata(url, timeout=5):
    video_id = extract_youtube_id(url)
    if not video_id:
        return None

    try:
        oembed_url = f"https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v={video_id}&format=json"

        req = urllib.request.Request(oembed_url)
        with urllib.request.build_opener(_SafeRedirect()).open(req, timeout=timeout) as response:
            data = json.loads(response.read(256 * 1024).decode("utf-8"))

        thumbnail = _safe_http_asset(data.get("thumbnail_url", ""), oembed_url)

        return {
            "title": data.get("title", ""),
            "description": f"{data.get('author_name', 'Unknown')}",
            "image": thumbnail,
            "url": url,
            "request_url": url,
            "site_name": "YouTube",
            "type": "video",
            "favicon": "https://www.youtube.com/s/desktop/9c0f82da/img/favicon_144x144.png",
            "author": data.get("author_name", ""),
            "video_id": video_id,
        }
    except Exception:
        return None


def fetch_twitter_metadata(url, timeout=5):
    try:
        oembed_url = f"https://publish.twitter.com/oembed?url={quote(url)}"

        req = urllib.request.Request(oembed_url)
        with urllib.request.build_opener(_SafeRedirect()).open(req, timeout=timeout) as response:
            data = json.loads(response.read(256 * 1024).decode("utf-8"))

        return {
            "title": data.get("author_name", "Tweet"),
            "description": re.sub(r"<[^>]+>", "", data.get("html", "")),
            "image": "",
            "url": url,
            "request_url": url,
            "site_name": "X (Twitter)",
            "type": "article",
            "favicon": "https://abs.twimg.com/favicons/twitter.3.ico",
            "author": data.get("author_name", ""),
        }
    except Exception:
        return None


def _host_matches(url, domains):
    host = (urlparse(url).hostname or "").lower()
    return any(host == d or host.endswith("." + d) for d in domains)


def is_youtube_url(url):
    return _host_matches(url, ("youtube.com", "youtu.be"))


def is_twitter_url(url):
    return _host_matches(url, ("twitter.com", "x.com"))


class MetaTagParser(HTMLParser):

    def __init__(self):
        super().__init__()
        self.metadata = {
            "title": "",
            "description": "",
            "image": "",
            "url": "",
            "site_name": "",
            "type": "website",
            "favicon": "",
        }
        self.in_head = False
        self.svg_depth = 0
        self.in_title = False
        self.title_text = ""
        self.favicon_candidates = []

    def handle_starttag(self, tag, attrs):
        attrs_dict = dict(attrs)
        tag = tag.lower()

        if tag == "head":
            self.in_head = True
        elif tag == "svg":
            self.svg_depth += 1

        if tag == "title" and self.svg_depth == 0 and (self.in_head or not self.metadata["title"]):
            self.in_title = True

        if tag == "link":
            rel = attrs_dict.get("rel") or ""
            href = attrs_dict.get("href") or ""
            sizes = attrs_dict.get("sizes") or ""
            link_type = attrs_dict.get("type") or ""

            if rel and href and ("icon" in rel.lower()):
                size = 0
                if sizes and "x" in sizes:
                    try:
                        size = int(sizes.split("x")[0])
                    except ValueError:
                        size = 0

                priority = 0
                if ".svg" in href.lower() or "svg" in link_type.lower():
                    priority = 3  # SVG is scalable, high priority
                elif ".png" in href.lower() or "png" in link_type.lower():
                    priority = 2
                elif ".ico" in href.lower() or "ico" in link_type.lower():
                    priority = 1
                else:
                    priority = 1  # Default for unknown formats

                self.favicon_candidates.append(
                    {"href": href, "size": size, "priority": priority, "rel": rel}
                )

                if not self.metadata["favicon"]:
                    self.metadata["favicon"] = href

        if tag == "meta":
            content = attrs_dict.get("content") or ""

            if "property" in attrs_dict and content:
                prop = (attrs_dict["property"] or "").lower()

                if prop == "og:title":
                    self.metadata["title"] = content
                elif prop == "og:description":
                    self.metadata["description"] = content
                elif prop == "og:image":
                    self.metadata["image"] = content
                elif prop == "og:url":
                    self.metadata["url"] = content
                elif prop == "og:site_name":
                    self.metadata["site_name"] = content
                elif prop == "og:type":
                    self.metadata["type"] = content

            if "name" in attrs_dict and content:
                name = (attrs_dict["name"] or "").lower()

                if name == "twitter:title" and not self.metadata["title"]:
                    self.metadata["title"] = content
                elif name == "twitter:description" and not self.metadata["description"]:
                    self.metadata["description"] = content
                elif name == "twitter:image" and not self.metadata["image"]:
                    self.metadata["image"] = content
                elif name == "description" and not self.metadata["description"]:
                    self.metadata["description"] = content

    def handle_data(self, data):
        if self.in_title:
            self.title_text += data

    def handle_endtag(self, tag):
        tag = tag.lower()
        if tag == "head":
            self.in_head = False
        elif tag == "svg":
            self.svg_depth = max(0, self.svg_depth - 1)
        elif tag == "title" and self.in_title:
            self.in_title = False
            if not self.metadata["title"]:
                self.metadata["title"] = self.title_text.strip()

    def get_best_favicon(self):
        if not self.favicon_candidates:
            return self.metadata["favicon"]

        def score(fav):
            size = fav["size"]
            priority = fav["priority"]
            if 32 <= size <= 128:
                size_score = size
            elif size > 128:
                size_score = 128 - (size - 128) // 10
            else:
                size_score = size
            return (priority, size_score)

        sorted_favicons = sorted(self.favicon_candidates, key=score, reverse=True)
        return (
            sorted_favicons[0]["href"] if sorted_favicons else self.metadata["favicon"]
        )


def _safe_http_asset(candidate, base_url):
    if not candidate:
        return ""
    resolved = candidate if candidate.startswith(("http://", "https://")) else urljoin(base_url, candidate)
    parsed = urlparse(resolved)
    if parsed.scheme not in ("http", "https") or not parsed.netloc:
        return ""
    if not _resolves_public(parsed.hostname):
        return ""
    return resolved


def fetch_preview(url, timeout=5):
    try:
        parsed = urlparse(url)
        if not parsed.scheme or not parsed.netloc:
            return {"error": "Invalid URL"}

        if parsed.scheme not in ("http", "https"):
            return {"error": "Unsupported scheme"}

        if not _resolves_public(parsed.hostname):
            return {"error": "Blocked address"}

        if is_youtube_url(url):
            result = fetch_youtube_metadata(url, timeout)
            if result:
                return result

        if is_twitter_url(url):
            result = fetch_twitter_metadata(url, timeout)
            if result:
                return result

        headers = {
            "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "en-US,en;q=0.5",
            "Accept-Encoding": "identity",
            "Connection": "close",
        }

        req = urllib.request.Request(url, headers=headers)

        with urllib.request.build_opener(_SafeRedirect()).open(req, timeout=timeout) as response:
            final_url = response.geturl()
            final_parsed = urlparse(final_url)

            if not _resolves_public(final_parsed.hostname):
                return {"error": "Blocked address"}

            content_type = (response.headers.get("Content-Type") or "").lower()
            if "text/html" not in content_type and "application/xhtml+xml" not in content_type:
                return {"error": "Not an HTML page"}

            html = response.read(500 * 1024).decode("utf-8", errors="ignore")

        parser = MetaTagParser()
        parser.feed(html)

        base_url = f"{final_parsed.scheme}://{final_parsed.netloc}"
        metadata = parser.metadata

        best_favicon = parser.get_best_favicon()
        if best_favicon:
            metadata["favicon"] = best_favicon

        metadata["image"] = _safe_http_asset(metadata["image"], final_url)
        metadata["favicon"] = _safe_http_asset(metadata["favicon"], final_url) or f"{base_url}/favicon.ico"

        if not metadata["url"]:
            metadata["url"] = url

        metadata["request_url"] = url

        if not metadata["site_name"]:
            metadata["site_name"] = final_parsed.netloc

        return metadata

    except urllib.error.HTTPError as e:
        return {"error": f"HTTP {e.code}", "url": url, "request_url": url}
    except urllib.error.URLError as e:
        return {
            "error": f"Connection failed: {e.reason}",
            "url": url,
            "request_url": url,
        }
    except Exception as e:
        return {"error": f"Failed to parse: {str(e)}", "url": url, "request_url": url}


def main():
    if len(sys.argv) < 2:
        print(json.dumps({"error": "No URL provided"}))
        sys.exit(1)

    url = sys.argv[1]
    try:
        timeout = max(1, min(30, int(sys.argv[2]))) if len(sys.argv) > 2 else 5
    except ValueError:
        timeout = 5

    result = fetch_preview(url, timeout)
    print(json.dumps(result, ensure_ascii=False))


if __name__ == "__main__":
    main()
