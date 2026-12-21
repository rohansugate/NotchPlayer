#!/usr/bin/env node
// Local stand-in for the licence and update endpoints.
// POST /api/activate, POST /api/check, GET /api/pubkey, GET /update.json
import { createServer } from "node:http";
import { generateKeyPairSync, sign, createPrivateKey, createPublicKey } from "node:crypto";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const keyFile = join(here, "stub-key.json");
const requested = Number(process.env.NOTCHPLAYER_PORT || process.env.PORT || 8787);
const port = Number.isFinite(requested) && requested > 0 && requested < 65536 ? requested : 8787;
const version = "0.1.0";

let privateKey;
let publicKey;

if (existsSync(keyFile)) {
  const saved = JSON.parse(readFileSync(keyFile, "utf8"));
  privateKey = createPrivateKey(saved.privatePem);
  publicKey = createPublicKey(saved.publicPem);
} else {
  const pair = generateKeyPairSync("ed25519");
  const privatePem = pair.privateKey.export({ format: "pem", type: "pkcs8" }).toString();
  const publicPem = pair.publicKey.export({ format: "pem", type: "spki" }).toString();
  privateKey = createPrivateKey(privatePem);
  publicKey = createPublicKey(publicPem);
  writeFileSync(keyFile, JSON.stringify({ privatePem, publicPem }, null, 2));
  console.log("generated a new Ed25519 keypair in stub-key.json");
}

const spki = publicKey.export({ format: "der", type: "spki" });
const rawPublic = Buffer.from(spki.subarray(spki.length - 32)).toString("base64");

function envelope(payload) {
  const body = Buffer.from(JSON.stringify(payload));
  return {
    payload: body.toString("base64"),
    signature: sign(null, body, privateKey).toString("base64")
  };
}

function feed() {
  return {
    version,
    build: 1,
    highlights: [
      {
        symbol: "rectangle.topthird.inset.filled",
        title: "The island",
        text: "Hover to peek at the song, click to open the player."
      },
      {
        symbol: "text.quote",
        title: "Lyrics, word by word",
        text: "Lines, Big Words and Lens, on the desktop."
      }
    ],
    added: [
      "Island with Classic and Floating shapes",
      "Now Playing from Music and Spotify",
      "Three lyric styles with a desktop stage"
    ],
    fixed: [],
    date: new Date().toISOString().slice(0, 10),
    url: `http://127.0.0.1:${port}/download/NotchPlayer-${version}.zip`,
    size: 0,
    sha256: "",
    minimumSystem: "14.0"
  };
}

function readBody(request) {
  return new Promise((resolve, reject) => {
    let raw = "";
    request.on("data", (chunk) => {
      raw += chunk;
      if (raw.length > 64 * 1024) {
        request.destroy();
        reject(new Error("body too large"));
      }
    });
    request.on("end", () => resolve(raw));
    request.on("error", reject);
  });
}

function send(response, status, object) {
  const body = Buffer.from(JSON.stringify(object));
  response.writeHead(status, {
    "content-type": "application/json",
    "content-length": body.length
  });
  response.end(body);
}

const server = createServer(async (request, response) => {
  const url = new URL(request.url, `http://${request.headers.host}`);
  console.log(`${request.method} ${url.pathname}`);

  try {
    if (request.method === "GET" && url.pathname === "/api/pubkey") {
      return send(response, 200, { publicKey: rawPublic, algorithm: "Ed25519" });
    }

    if (request.method === "GET" && url.pathname === "/update.json") {
      return send(response, 200, feed());
    }

    if (
      request.method === "POST" &&
      (url.pathname === "/api/activate" || url.pathname === "/api/check")
    ) {
      let data = {};
      try {
        data = JSON.parse((await readBody(request)) || "{}");
      } catch {
        return send(response, 400, { error: "bad json" });
      }

      if (url.pathname === "/api/activate" && !data.code) {
        return send(response, 400, { error: "code required" });
      }

      return send(
        response,
        200,
        envelope({
          code: data.code || "",
          device: data.device || "",
          kind: data.kind || "mac",
          product: "notchplayer",
          issued: new Date().toISOString()
        })
      );
    }

    return send(response, 404, { error: "not found" });
  } catch (error) {
    return send(response, 500, { error: String(error) });
  }
});

server.listen(port, "127.0.0.1", () => {
  const address = server.address();
  console.log(`stub api on http://127.0.0.1:${address.port}`);
});
