#!/bin/bash
# Validate before copying files or changing service state.
[ "$(uname -m)" = x86_64 ] && [ "$(cat /opt/pakfire/db/core/mine 2>/dev/null)" = 207 ] || {
    echo 'Requires IPFire Core 207 on x86_64' >&2; exit 1;
}
# Install the DNS Firewall custom-list community plugin on Core 203/204.

set -Eeuo pipefail

readonly PACKAGE_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly BACKUP_DIR="/root/dns-firewall-custom-lists-backup-$(date +%Y%m%d-%H%M%S)"
readonly LOCK_FILE="/var/ipfire/dns/rpz-update.lock"
readonly ORIGINAL_DIR="/var/ipfire/dns/custom-lists-original"

if [[ ${EUID} -ne 0 ]]; then
	echo "This installer must be run as root." >&2
	exit 1
fi

for command in jq curl flock perl timeout; do
	command -v "${command}" >/dev/null || {
		echo "Required command is missing: ${command}" >&2
		exit 1
	}
done

if [[ ! -f /srv/web/ipfire/cgi-bin/dnsbl.cgi || ! -f /usr/local/bin/update-rpzs ]]; then
	echo "This system does not appear to contain the IPFire DNS Firewall files." >&2
	exit 1
fi

core="$(cat /opt/pakfire/db/core/mine 2>/dev/null || true)"
if [[ "${core}" != "207" ]]; then
	echo "Unsupported IPFire Core Update: ${core:-unknown}. Supported: 207." >&2
	exit 1
fi

# Do not silently reuse an official-file baseline from another Core Update.
baseline_needs_core_marker=0
if [[ -s "${ORIGINAL_DIR}/dnsbl.cgi" && -s "${ORIGINAL_DIR}/update-rpzs" ]]; then
	baseline_core="$(cat "${ORIGINAL_DIR}/core" 2>/dev/null || true)"
	# Official core207 commit 6d60136: promote a previous marker ONLY when
	# both restoration files are byte-identical to the verified Core 207 files.
	if [[ "${baseline_core}" != "${core}" &&
		"$(sha256sum "${ORIGINAL_DIR}/dnsbl.cgi" | cut -d' ' -f1)" == "51f8bb5ab75e9793f376957e9f7ac7ab3849357bf6ed295a3c3c0a159dfc7e23" &&
		"$(sha256sum "${ORIGINAL_DIR}/update-rpzs" | cut -d' ' -f1)" == "95c23bda9f4aa5f63f03cf64913f7333987a35bd6aee9cf8888222fcf0bb09ce" ]]; then
		baseline_core="${core}"
		baseline_needs_core_marker=1
	fi
	if [[ "${baseline_core}" != "${core}" ]]; then
		echo "Existing DNS Firewall baseline is from Core ${baseline_core:-unknown}; current Core is ${core}." >&2
		echo "Obtain verified official files for the current Core before reinstalling; baseline preserved." >&2
		exit 1
	fi
fi

echo
echo "==> Preparing to install DNS Firewall Custom Lists"
echo "This will extend the built-in DNS Firewall and preserve the official files for removal."
read -r -p "Continue? (y/N): " confirm
if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
	echo "Operation cancelled."
	exit 0
fi

perl -c "${PACKAGE_DIR}/src/srv/web/ipfire/cgi-bin/dnsbl.cgi" >/dev/null
bash -n "${PACKAGE_DIR}/src/usr/local/bin/update-rpzs"
perl -c "${PACKAGE_DIR}/install-lang-entries.pl" >/dev/null
perl -c "${PACKAGE_DIR}/uninstall-lang-entries.pl" >/dev/null

# Keep the same lock inode across installation, updates, and removal.
exec 9<>"${LOCK_FILE}"
flock -x 9

if [[ "${baseline_needs_core_marker}" == 1 ]]; then
	mkdir -p "${BACKUP_DIR}/baseline"
	[[ ! -f "${ORIGINAL_DIR}/core" ]] || cp -a "${ORIGINAL_DIR}/core" "${BACKUP_DIR}/baseline/core.before"
	printf '%s\n' "${core}" > "${ORIGINAL_DIR}/core"
fi

# Preserve the pre-extension CGI and official updater once. Upgrades must never
# overwrite this baseline, because uninstall.sh uses it for restoration.
if [[ ! -s "${ORIGINAL_DIR}/dnsbl.cgi" || ! -s "${ORIGINAL_DIR}/update-rpzs" ]]; then
	if grep -q 'custom_dnsbl.json' /srv/web/ipfire/cgi-bin/dnsbl.cgi /usr/local/bin/update-rpzs; then
		echo "Cannot capture an official baseline from already extended DNS Firewall files." >&2
		exit 1
	fi
	mkdir -p "${ORIGINAL_DIR}"
	cp -a /srv/web/ipfire/cgi-bin/dnsbl.cgi "${ORIGINAL_DIR}/dnsbl.cgi"
	cp -a /usr/local/bin/update-rpzs "${ORIGINAL_DIR}/update-rpzs"
	chmod 0755 "${ORIGINAL_DIR}/dnsbl.cgi" "${ORIGINAL_DIR}/update-rpzs"
	printf '%s\n' "${core}" > "${ORIGINAL_DIR}/core"
fi

mkdir -p "${BACKUP_DIR}/cgi" "${BACKUP_DIR}/bin" "${BACKUP_DIR}/lang" "${BACKUP_DIR}/fcron" "${BACKUP_DIR}/dns"
cp -a /srv/web/ipfire/cgi-bin/dnsbl.cgi "${BACKUP_DIR}/cgi/"
cp -a /usr/local/bin/update-rpzs "${BACKUP_DIR}/bin/"
[[ ! -e /usr/local/bin/update-custom-rpzs ]] || cp -a /usr/local/bin/update-custom-rpzs "${BACKUP_DIR}/bin/"
for language in en zh tw; do
    [[ ! -f /var/ipfire/langs/$language.pl ]] || cp -a /var/ipfire/langs/$language.pl "${BACKUP_DIR}/lang/"
done
[[ ! -e /etc/fcron.minutely/update-custom-rpzs ]] || cp -a /etc/fcron.minutely/update-custom-rpzs "${BACKUP_DIR}/fcron/"
[[ ! -e /var/ipfire/dns/custom_dnsbl.json ]] || cp -a /var/ipfire/dns/custom_dnsbl.json "${BACKUP_DIR}/dns/"

install -m 0755 "${PACKAGE_DIR}/src/srv/web/ipfire/cgi-bin/dnsbl.cgi" /srv/web/ipfire/cgi-bin/dnsbl.cgi
install -m 0755 "${PACKAGE_DIR}/src/usr/local/bin/update-rpzs" /usr/local/bin/update-rpzs

# Custom HTTPS feeds now use the official update-rpzs entrypoint. Remove the
# legacy standalone updater and its minutely scheduler after backing them up.
rm -f /usr/local/bin/update-custom-rpzs /etc/fcron.minutely/update-custom-rpzs

install -d -m 755 /var/ipfire/community-lang /var/ipfire/addon-lang
cp -R "${PACKAGE_DIR}/src/var/ipfire/community-lang/." /var/ipfire/community-lang/
cp -R "${PACKAGE_DIR}/src/var/ipfire/addon-lang/." /var/ipfire/addon-lang/
for language in en zh tw; do
    if [[ -f /var/ipfire/langs/$language.pl ]]; then
        perl "${PACKAGE_DIR}/install-lang-entries.pl" "/var/ipfire/langs/$language.pl" "${PACKAGE_DIR}/lang/$language.pl"
    fi
done
if [[ -x /usr/local/bin/update-lang-cache ]]; then /usr/local/bin/update-lang-cache; fi

if [[ ! -s /var/ipfire/dns/custom_dnsbl.json ]]; then
	printf '[]\n' > /var/ipfire/dns/custom_dnsbl.json
fi
jq 'map(del(.update_interval))' /var/ipfire/dns/custom_dnsbl.json > /var/ipfire/dns/custom_dnsbl.json.new
mv /var/ipfire/dns/custom_dnsbl.json.new /var/ipfire/dns/custom_dnsbl.json
chmod 0644 /var/ipfire/dns/custom_dnsbl.json

while IFS= read -r zone; do
	[[ "${zone}" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,252}$ ]] || continue
	rm -f "/var/lib/knot-resolver/zones/.${zone}.last-attempt"
done <<< "$(jq -r '.[] | select(.custom == true) | .zone' /var/ipfire/dns/custom_dnsbl.json)"

touch "${LOCK_FILE}"
chown root:nobody "${LOCK_FILE}"
chmod 0660 "${LOCK_FILE}"

perl -c /srv/web/ipfire/cgi-bin/dnsbl.cgi >/dev/null
bash -n /usr/local/bin/update-rpzs
/usr/local/bin/dnsctrl reload 9>&-

echo "Installation completed."
echo "Backup: ${BACKUP_DIR}"
echo "Open: https://<ipfire-address>:444/cgi-bin/dnsbl.cgi"
