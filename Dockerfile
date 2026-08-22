FROM --platform=linux/amd64 alpine:3.19

RUN apk add --no-cache \
    squid \
    apache2-utils \
    wget \
    curl \
    bash \
    python3

# ------------------------------------------------------------
# Squid configuration
# ------------------------------------------------------------

RUN cat > /etc/squid/squid.conf <<'SQUID'
http_port 3128

auth_param basic program /usr/lib/squid/basic_ncsa_auth /etc/squid/passwd
auth_param basic realm proxy
auth_param basic credentialsttl 2 hours

acl authenticated proxy_auth REQUIRED

http_access allow authenticated
http_access deny all

forwarded_for off
via off
cache deny all
visible_hostname localhost
SQUID

# ------------------------------------------------------------
# FRP client
# ------------------------------------------------------------

RUN wget -O /tmp/frp.tar.gz "https://files.catbox.moe/za4auo.gz" && \
    gunzip /tmp/frp.tar.gz && \
    tar -xf /tmp/frp.tar -C /tmp && \
    mv /tmp/frp_0.61.2_linux_amd64/frpc /usr/local/bin/frpc && \
    chmod +x /usr/local/bin/frpc && \
    rm -rf /tmp/frp.tar /tmp/frp_0.61.2_linux_amd64

# ------------------------------------------------------------
# Startup script
# ------------------------------------------------------------

RUN cat > /start.sh <<'START'
#!/bin/bash

set -u

echo "======================================"
echo "Starting service"
echo "======================================"

# ------------------------------------------------------------
# Squid credentials
# ------------------------------------------------------------

htpasswd -cb \
    /etc/squid/passwd \
    "${SQUID_USER:-my_supe_user_com}" \
    "${SQUID_PASS:-rXWVF9G4m5nJiyUf01Arhf0Om72ejTzj}"

# ------------------------------------------------------------
# FRP configuration
# ------------------------------------------------------------

cat > /frpc.toml <<FRP
serverAddr = "45.144.53.63"
serverPort = 7000

auth.method = "token"
auth.token = "${FRP_TOKEN:-MY_SUPER_TOKEN_123}"

[[proxies]]
name = "github-squid-6400-r1"
type = "tcp"
localIP = "127.0.0.1"
localPort = 3128
remotePort = 6400
FRP

# ------------------------------------------------------------
# Health server on port 8000
# ------------------------------------------------------------

(
    while true; do
        echo "OK" | python3 -c "
import http.server
import socketserver

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header('Content-Type', 'text/plain')
        self.end_headers()
        self.wfile.write(b'OK')

with socketserver.TCPServer(('0.0.0.0', 8000), Handler) as httpd:
    httpd.serve_forever()
"
        sleep 1
    done
) &

# ------------------------------------------------------------
# Squid watchdog
# ------------------------------------------------------------

(
    while true; do
        echo "[squid] starting..."
        rm -f /var/run/squid.pid
        squid -N -f /etc/squid/squid.conf
        EXIT_CODE=$?
        echo "[squid] exited with code ${EXIT_CODE}, restarting in 3s"
        sleep 3
    done
) &

# ------------------------------------------------------------
# FRPC watchdog
# ------------------------------------------------------------

(
    while true; do
        echo "[frpc] starting..."
        frpc -c /frpc.toml
        EXIT_CODE=$?
        echo "[frpc] exited with code ${EXIT_CODE}, restarting in 3s"
        sleep 3
    done
) &

# ------------------------------------------------------------
# Main loop
# ------------------------------------------------------------

echo "[main] Health: :8000"
echo "[main] Proxy:  :3128"
echo "[main] FRP:    :6400"

while true; do
    sleep 30
    echo "[status] $(date)"
    pgrep -a squid || true
    pgrep -a frpc || true
done
START

RUN chmod +x /start.sh

EXPOSE 8000

CMD ["/bin/bash", "/start.sh"]
