#!/usr/bin/env bash

set -euo pipefail

URL="${1:-}"

if [[ -z "$URL" ]]; then
  echo "Usage: $0 <url>" >&2
  exit 1
fi

for cmd in curl jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: $cmd is not installed." >&2
    exit 1
  fi
done

# Create temporary files
TEMP_DIR=$(mktemp -d)

trap 'rm -rf "$TEMP_DIR"' EXIT

REQUEST_FILE="$TEMP_DIR/request.txt"
RESPONSE_FILE="$TEMP_DIR/response.txt"
VERBOSE_FILE="$TEMP_DIR/verbose.txt"
METADATA_FILE="$TEMP_DIR/metadata.json"

# Send the HTTP request
curl -q \
  --silent \
  --show-error \
  --verbose \
  --http1.1 \
  --connect-timeout 15 \
  --max-time 60 \
  --dump-header "$RESPONSE_FILE" \
  --output /dev/null \
  --write-out '%{json}' \
  --url "$URL" \
  > "$METADATA_FILE" \
  2> "$VERBOSE_FILE" || {
    grep '^curl:' "$VERBOSE_FILE" >&2 || true
    exit 1
  }

# Extract outgoing request headers
sed -n 's/^> //p' "$VERBOSE_FILE" |
  tr -d '\r' > "$REQUEST_FILE"

# Generate JSON
jq -n \
  --arg url "$URL" \
  --rawfile request "$REQUEST_FILE" \
  --rawfile response "$RESPONSE_FILE" \
  --slurpfile metadata "$METADATA_FILE" '
  # Convert header lines into a JSON object
  def parse_headers:
    reduce (
      .[]
      | select(test("^[^:]+:"))
      | capture("^(?<key>[^:]+):[ \t]*(?<value>.*)$")
    ) as $header (
      {};
      if has($header.key) then
        .[$header.key] |= (
          if type == "array" then
            . + [$header.value]
          else
            [., $header.value]
          end
        )
      else
        .[$header.key] = $header.value
      end
    );

  # Normalize line endings
  def lines:
    gsub("\r"; "")
    | split("\n")
    | map(select(length > 0));

  ($metadata[0]) as $meta |

  # Extract the last request
  ($request | lines) as $req |
  (
    $req
    | map(
        select(test("^[A-Z]+ .* HTTP/"))
      )
    | last
    | split(" ")
  ) as $requestLine |

  # Extract the final response header block
  (
    $response
    | gsub("\r"; "")
    | split("\n\n")
    | map(select(startswith("HTTP/")))
    | last
    | lines
  ) as $res |

  ($res[0] | split(" ")) as $statusLine |

  {
    Request: {
      URL: $url,
      Method: $requestLine[0],
      Path: $requestLine[1],
      Protocol: $requestLine[2],
      Headers: (
        $req
        | reduce .[] as $line (
            [];
            if ($line | test("^[A-Z]+ .* HTTP/")) then
              []
            else
              . + [$line]
            end
          )
        | parse_headers
      )
    },
    Response: {
      URL: $meta.url_effective,
      StatusCode: $meta.http_code,
      StatusText: ($statusLine[2:] | join(" ")),
      Protocol: $statusLine[0],
      Headers: ($res[1:] | parse_headers),
      RemoteAddress: $meta.remote_ip,
      RemotePort: $meta.remote_port,
      LocalAddress: $meta.local_ip,
      LocalPort: $meta.local_port,
      ContentType: $meta.content_type,
      RedirectURL: $meta.redirect_url,
      Size: {
        Headers: $meta.size_header,
        Body: $meta.size_download
      },
      Timing: {
        DNSLookup: $meta.time_namelookup,
        Connect: $meta.time_connect,
        TLSHandshake: $meta.time_appconnect,
        FirstByte: $meta.time_starttransfer,
        Total: $meta.time_total
      }
    }
  }
'