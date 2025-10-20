import http from "node:http";
import fetch from "node-fetch"; // How we are actually proxying the assets
import kuler from "kuler"; // Console colors
import contentType from "content-type"; // Get the MIME type of the asset
import fs from "node:fs/promises"; // Read local template files
import { hostname } from "node:os"; // Computer's hostname
import process from "node:process";

console.log(`
██████╗ ██╗   ██╗███████╗███████╗██╗   ██╗
██╔══██╗██║   ██║██╔════╝██╔════╝╚██╗ ██╔╝
██████╔╝██║   ██║█████╗  █████╗   ╚████╔╝ 
██╔══██╗██║   ██║██╔══╝  ██╔══╝    ╚██╔╝  
██████╔╝╚██████╔╝██║     ██║        ██║   
╚═════╝  ╚═════╝ ╚═╝     ╚═╝        ╚═╝                                          
`);

const server = http.createServer();
const url = "https://jordansmath.work";
const PORT = process.env.PORT || 8080;

server.on("request", async (req, res) => {
  try {
    const asset_url = new URL(url + req.url);

    // Serve local index.html for root requests
    if (asset_url.pathname === "/" || asset_url.pathname === "/index.html") {
      try {
        const html = await fs.readFile(new URL("./templates/index.html", import.meta.url), "utf8");
        res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
        res.end(html);
        return;
      } catch (err) {
        res.writeHead(500, { "Content-Type": "text/plain; charset=utf-8" });
        res.end("Internal Server Error: could not read local index.html\n" + String(err.message));
        return;
      }
    }

    // Proxy other requests to the upstream site with error handling
    let asset;
    try {
      asset = await fetch(`${asset_url.origin}${asset_url.pathname}`); // Get the asset from the website
    } catch (err) {
      res.writeHead(502, { "Content-Type": "text/plain; charset=utf-8" });
      res.end("Bad Gateway: upstream fetch failed\n" + String(err.message));
      return;
    }

    const ctHeader = asset.headers.get("content-type") || "application/octet-stream";
    let mimeType;
    try {
      mimeType = contentType.parse(ctHeader).type;
    } catch (e) {
      // Fallback if parsing fails
      mimeType = ctHeader.split(";")[0];
    }

    res.writeHead(asset.status, {
      "Content-Type": mimeType,
    }); // Send the HTTP status code set the MIME type
    res.end(Buffer.from(await asset.arrayBuffer())); // Write the asset to the response
  } catch (err) {
    // Catch-all to avoid crashing the process
    res.writeHead(500, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Internal Server Error\n" + String(err.message));
  }
});

server.on("listening", () => {
  console.log(
    kuler(`Server has been started! Listening on port ${PORT}`, "#00ff00"),
  );
  // Try to determine the public IP for FreeDNS instructions
  (async () => {
    const SUBDOMAIN = process.env.SUBDOMAIN; // optional: e.g. mysub.yourdomain.com
    let publicIp = null;
    try {
      const ipRes = await fetch("https://api.ipify.org?format=json", { timeout: 3000 });
      if (ipRes && ipRes.ok) {
        const body = await ipRes.json();
        publicIp = body.ip;
      }
    } catch (e) {
      // ignore - we'll print a fallback message below
    }

    if (publicIp) {
      console.log(kuler(`Detected public IP: ${publicIp}`, "#00ffff"));
      if (SUBDOMAIN) {
        console.log(
          kuler(
            `Create an A record in FreeDNS: ${SUBDOMAIN} -> ${publicIp}`,
            "#0000ff",
          ),
        );
        const urlHost = SUBDOMAIN;
        const portPart = PORT && String(PORT) !== "80" ? `:${PORT}` : "";
        console.log(
          kuler(`Then open: http://${urlHost}${portPart}/ (will serve templates/index.html)`, "#00ff00"),
        );
      } else {
        console.log(
          kuler(
            `No SUBDOMAIN set. In FreeDNS add an A record pointing your subdomain to ${publicIp}`,
            "#0000ff",
          ),
        );
        console.log(kuler(`Example: mysub.example.com -> ${publicIp}`, "#0000ff"));
      }
    } else {
      console.log(
        kuler(
          "Could not determine public IP automatically. If you're on a home connection, run:\n  curl https://api.ipify.org\nthen paste that IP into FreeDNS as an A record.",
          "#ff8800",
        ),
      );
    }
  })();
  if (process.env.REPL_SLUG && process.env.REPL_OWNER)
    console.log(
      "Link to view: " +
        kuler(
          `https://${process.env.REPL_SLUG}.${process.env.REPL_OWNER}.repl.co`,
          "#0000ff",
        ),
    );
  else {
    console.log(
      kuler(`Links to view: http://${hostname()}:${PORT}`, "#0000ff"),
    );
    console.log(kuler(`              http://127.0.0.1:${PORT}`, "#0000ff"));
    console.log(kuler(`              http://0.0.0.0:${PORT}`, "#0000ff"));
  }
});

// Here we start the proxy
server.listen({ port: PORT });
