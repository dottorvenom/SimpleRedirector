# SimpleRedirector
A Simple Way to Build a Redirector with Docker and Nginx

A small `nginx:alpine` container that acts as a **reverse proxy**: it listens
on a local host address and transparently serves a remote site, rewriting the
`Host` header and SNI so the upstream returns the correct virtual host and a
valid certificate.

In the default configuration:

```
https://192.168.0.1:9999   ───►   https://www.binaryworld.it
```

A client on another host that opens `https://192.168.0.1:9999` is served the
`www.binaryworld.it` interface, without ever contacting that domain directly.

---

## How it works

1. nginx terminates TLS locally with a **self-signed certificate** issued for
   the host IP (with a `subjectAltName = IP:` entry).
2. It opens a fresh TLS connection to the upstream, this time sending the
   correct `Host` header and SNI name, so shared hosting / CDNs route the
   request to the right virtual host and present their valid certificate.
3. Absolute links and redirects pointing at `www.binaryworld.it` are rewritten
   back to the redirector address via `proxy_redirect` and `sub_filter`, so the
   client's browser stays on the proxy instead of "escaping" to the real site.

```mermaid
flowchart LR
    A["https://192.168.0.1:9999"] --> B["https://www.binaryworld.it"]
```

Because of step 3, dynamic sites (WordPress and similar) usually work, but
double-check: some generate URLs via JavaScript or store an absolute
`siteurl`/`home` that may still need adjusting.

---

## Files

| File                  | Purpose                                             |
|-----------------------|-----------------------------------------------------|
| `setup-redirector.sh` | Build + run helper (cert generation, start/stop/…)  |
| `Dockerfile`          | Image definition (`nginx:alpine`)                   |
| `nginx.conf`          | Reverse-proxy configuration                         |
| `certs/`              | Generated self-signed cert/key (created on first run)|

---

## Usage

```bash
chmod +x setup-redirector.sh
./setup-redirector.sh            # generate cert, build image, start container
./setup-redirector.sh stop       # stop and remove the container
./setup-redirector.sh restart    # recreate from scratch
./setup-redirector.sh logs       # follow nginx logs
```

The container is published only on the chosen host IP + port
(`-p 192.168.0.1:9999:443`), so it is **not** bound to every interface of the
host.

## Parameters you can customize

### In `setup-redirector.sh`

These can be edited directly at the top of the script, or overridden via
environment variables at launch (`HOST_IP=10.0.0.5 ./setup-redirector.sh`).

| Variable         | Default            | What it controls                                             |
|------------------|--------------------|--------------------------------------------------------------|
| `HOST_IP`        | `192.168.0.1`     | Host interface the service is exposed on                     |
| `HOST_PORT`      | `9999`             | Host port (mapped to container's 443)                        |
| `CONTAINER_NAME` | `redirector`       | Name of the running container                                |
| `CERT_DIR`       | `./certs`          | Where the self-signed cert/key are stored and mounted from   |

Other things worth knowing in the script:

- **Restart policy** — the `docker run` line uses `--restart unless-stopped`.
  Remove it if you only ever want to start the container manually (on demand).
- **Certificate validity** — the `openssl req ... -days 365` controls how long
  the self-signed cert is valid.
- **Engine** — the script auto-detects `docker` or `podman`.

### In `nginx.conf`

| Setting                                   | What it controls                                              |
|-------------------------------------------|--------------------------------------------------------------|
| `set $upstream_host www.binaryworld.it;`  | **The upstream site.** Change this one line to retarget.     |
| `proxy_pass https://$upstream_host;`      | Switch to `http://` if the upstream is plain HTTP            |
| `resolver 1.1.1.1 8.8.8.8 ...;`           | DNS used to resolve the upstream — set your internal DNS here |
| `proxy_redirect ... https://$host:9999/;` | Must match `HOST_PORT` if you change it                      |
| `sub_filter '...' 'https://$host:9999';`  | Must match `HOST_PORT`; add rules for other absolute URLs    |
| `sub_filter_types ...;`                   | MIME types scanned for link rewriting                        |
| `ssl_protocols TLSv1.2 TLSv1.3;`          | Allowed TLS versions on the listener                         |

> If you change `HOST_PORT`, update both the `proxy_redirect` and `sub_filter`
> lines in `nginx.conf` so rewritten URLs carry the new port.

---

## Notes

- The client will see a certificate warning (self-signed). Accept it, or import
  `certs/cert.pem` into the client's trusted CA store.
- `verify` toward the upstream is left at nginx defaults; if the upstream has a
  valid public cert this works out of the box. For an upstream with a private CA,
  add `proxy_ssl_trusted_certificate` and `proxy_ssl_verify on;`.

#### An interesting hypothesis to validate is whether LLM-based agents enforce less restrictive security policies when prompts instruct them to target local or private network resources rather than publicly accessible hosts. This could potentially expose differences in safety guardrails, authorization checks, and restrictions applied to agent-driven operations.

