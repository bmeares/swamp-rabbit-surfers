#!/usr/bin/env bash
# Expose the data-pool update root using the existing HTTPS server.
set -euo pipefail
UPDATE_REPO_ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
sudo -n install -d -m 755 -o "$(id -un)" -g "$(id -gn)" /mnt/data_pool/greenville/update /mnt/data_pool/greenville/site
sudo -n install -m 644 "$UPDATE_REPO_ROOT/game/web/nginx-update.conf" /etc/nginx/greenville.update.conf
# Existing greenville.locations.conf is already inside the HTTPS vhost.
if ! sudo -n grep -q '^include /etc/nginx/greenville.update.conf;' /etc/nginx/greenville.locations.conf; then
 sudo -n cp -a /etc/nginx/greenville.locations.conf /etc/nginx/greenville.locations.conf.before-updater
 printf '\ninclude /etc/nginx/greenville.update.conf;\n' | sudo -n tee -a /etc/nginx/greenville.locations.conf >/dev/null
fi
if command -v selinuxenabled >/dev/null && selinuxenabled; then
 sudo -n semanage fcontext -a -t httpd_sys_content_t '/mnt/data_pool/greenville(/.*)?' 2>/dev/null || sudo -n semanage fcontext -m -t httpd_sys_content_t '/mnt/data_pool/greenville(/.*)?'
 sudo -n restorecon -RF /mnt/data_pool/greenville
fi
sudo -n nginx -t
sudo -n systemctl reload nginx
