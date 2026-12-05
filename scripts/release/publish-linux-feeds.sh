#!/usr/bin/env bash
# Publish the Linux files from one public GitHub release. Verify native installs
# separately, without package write credentials, on disposable Fedora/Arch hosts.
set +x
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
usage() {
    fail 'Usage: publish-linux-feeds.sh publish TAG ASSETS VERIFIED | verify {fedora44|arch} TAG ASSETS'
}

[[ $# == 4 ]] || usage
mode=$1
case "$mode" in
    publish)
        tag=$2 assets=$(realpath "$3") verified=$(realpath -m "$4")
        auth="${VDM_PACKAGES_USER:?publisher username required}:${VDM_PACKAGES_TOKEN:?publisher token required}"
        ;;
    verify) target=$2 tag=$3 assets=$(realpath "$4") ;;
    *) usage ;;
esac
unset VDM_PACKAGES_USER VDM_PACKAGES_TOKEN
origin=${VDM_PACKAGES_URL%/}
[[ "$origin" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || fail 'Expected VDM_PACKAGES_URL to be an HTTPS origin.'
[[ "$tag" =~ ^v([0-9]+\.[0-9]+\.[0-9]+)(-(alpha|beta|rc)\.[0-9]+)?$ ]] || fail "Invalid release tag: $tag"
version=${tag#v}
suffix=''
arch_repo=stable
if [[ "$version" == *-* ]]; then suffix=-preview; arch_repo=preview; fi
registry="$origin/api/packages/getBible"
rpm_group="fedora44$suffix"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export GNUPGHOME="$work/gnupg" LC_ALL=C
mkdir -m 0700 "$GNUPGHOME"
curl_args=(--disable --silent --show-error --proto '=https' --connect-timeout 15 --max-time 300)
public=(curl "${curl_args[@]}" --location --proto-redir '=https' --retry 2)

shopt -s nullglob
manifests=("$assets/getbible-$version-build."*"-linux-x64-manifest.json")
(( ${#manifests[@]} == 1 )) || fail "Expected exactly one Linux x64 release manifest for $tag"
manifest=${manifests[0]}
build=$(jq -er --arg version "$version" 'select(.release_version == $version and .target == "linux" and .architecture == "x64") | .build_number' "$manifest")
[[ "$build" =~ ^[1-9][0-9]*$ ]] || fail 'Invalid build number in release manifest.'
stem="getbible-$version-build.$build-linux-x64"
checksums="$assets/$stem-SHA256SUMS"
native_version="${version/-/\~}-$build"
arch_version="${version/-/}-$build"
rpm_name="getbible-$native_version.x86_64.rpm"
arch_name="getbible-$arch_version-x86_64.pkg.tar.zst"

verify_input() {
    local name=$1 digest bytes
    [[ -f "$assets/$name" && ! -L "$assets/$name" ]] || fail "Missing regular release file $name"
    digest=$(awk -v name="$name" 'NF==2 && $2==name {print $1}' "$checksums")
    [[ "$digest" =~ ^[0-9a-f]{64}$ ]] || fail "Expected exactly one checksum for $name"
    if [[ "$name" != "$stem-manifest.json" ]]; then
        bytes=$(stat --format=%s "$assets/$name")
        jq --exit-status --arg file "$name" --arg sha "$digest" --argjson bytes "$bytes" \
            '[.artifacts[] | select(.file == $file)] | length == 1 and .[0].sha256 == $sha and .[0].bytes == $bytes' \
            "$manifest" >/dev/null || fail "Release manifest disagrees on size or SHA-256: $name"
    fi
    printf '%s  %s\n' "$digest" "$assets/$name" | sha256sum --check --strict
}
verify_input "$stem-manifest.json"

# Gitea stores independent signing keys for each owner and package type.
registry_key() {
    local type=$1 key="$work/$1.key" fingerprint expected
    case "$type" in
        rpm) expected=28276024A37DD28C8BA69279913166FA191AC110 ;;
        arch) expected=0ACCB2CC81589105B9BB412293DAECCDA3325351 ;;
        *) fail "Unknown registry key type: $type" ;;
    esac
    "${public[@]}" --fail --output "$key" "$registry/$type/repository.key"
    fingerprint=$(gpg --batch --with-colons --show-keys "$key" |
        awk -F: '$1=="pub" {primary=1} $1=="fpr" && primary {print $10; primary=0}')
    [[ "$fingerprint" == "$expected" ]] || fail "Unexpected $type signing key: $fingerprint"
    printf '%s' "$fingerprint"
}

# Only the PUT request uses the publisher credential. Check an uncertain write
# by downloading anonymously so a lost response never requires replacing a file.
transfer() {
    local asset=$1 upload=$2 download=$3 destination=$4 status put_status attempt delay
    local url="$registry/$download" nonce="${GITHUB_RUN_ID:-0}-${GITHUB_RUN_ATTEMPT:-0}-$BASHPID-$RANDOM"
    local -a readback=("${public[@]}" --header 'Cache-Control: no-cache' --output "$destination" --write-out '%{http_code}')

    status=$("${readback[@]}" "$url?verify=$nonce-preflight") || status=000
    case "$status" in
        200) return 0 ;;
        404) ;;
        *) fail "Anonymous download failed with HTTP $status: $download" ;;
    esac

    for attempt in 1 2; do
        put_status=$(curl "${curl_args[@]}" --user "$auth" --upload-file "$asset" \
            --output /dev/null --write-out '%{http_code}' "$registry/$upload") || put_status=000
        printf 'Package upload attempt %s returned HTTP %s: %s\n' "$attempt" "$put_status" "$upload"
        case "$put_status" in
            200|201|409|000|408|429|5??) ;;
            *) fail "Upload failed with HTTP $put_status: $upload" ;;
        esac

        # A just-created file may be visible after the upload response. Each
        # read uses a fresh URL so a cached 404 cannot hide the actual file.
        for delay in 0 2 4 8 16 32 60; do
            if (( delay )); then sleep "$delay"; fi
            status=$("${readback[@]}" --retry 0 "$url?verify=$nonce-$attempt-$delay") || status=000
            case "$status" in
                200) return 0 ;;
                404|000|408|429|5??) ;;
                *) fail "Anonymous download failed with HTTP $status after upload HTTP $put_status: $download" ;;
            esac
        done

        # A successful or conflicting write must never be sent again here.
        # Retry an inconclusive write only after the origin still reports 404.
        case "$put_status:$status" in
            000:404|408:404|429:404|5??:404) ;;
            *) break ;;
        esac
    done
    fail "Package is unverified after upload HTTP $put_status and anonymous download HTTP $status: $download"
}

record() {
    local path=$1 url=$2 digest
    digest=$(sha256sum "$path")
    printf '%s  %s/%s\n' "${digest%% *}" "$registry" "$url" | tee -a "$verified/registry-sha256.txt"
}

publish() {
    local suite pool route arch_sig rpm_fp arch_fp file
    local deb="$assets/$stem.deb" rpm="$assets/$stem.rpm" arch="$assets/$stem.pkg.tar.zst"
    local signed="$verified/getbible-$version-build.$build-fedora44-x86_64-vdm-signed.rpm"
    for file in "$stem.deb" "$stem.rpm" "$stem.pkg.tar.zst" "$stem.tar.gz"; do verify_input "$file"; done
    [[ "$(dpkg-deb -f "$deb" Package)" == getbible && "$(dpkg-deb -f "$deb" Version)" == "$native_version" && "$(dpkg-deb -f "$deb" Architecture)" == amd64 ]]
    [[ "$(rpm -qp --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}.rpm' "$rpm")" == "$rpm_name" ]]
    tar --zstd -xOf "$arch" .PKGINFO > "$work/pkginfo"
    grep -Fx 'pkgname = getbible' "$work/pkginfo"
    grep -Fx "pkgver = $arch_version" "$work/pkginfo"
    grep -Fx 'arch = x86_64' "$work/pkginfo"

    mkdir -p "$verified"
    : > "$verified/registry-sha256.txt"
    rpm_fp=$(registry_key rpm)
    arch_fp=$(registry_key arch)
    printf 'Fedora signing key %s\nArch signing key %s\n' "$rpm_fp" "$arch_fp"
    for suite in jammy noble resolute trixie; do
        pool="debian/pool/$suite$suffix/main"
        route="$pool/getbible_${native_version}_amd64.deb"
        transfer "$deb" "$pool/upload" "$route" "$verified/$stem.deb"
        cmp "$deb" "$verified/$stem.deb"
        record "$verified/$stem.deb" "$route"
    done

    route="rpm/$rpm_group/package/getbible/$native_version/x86_64/$rpm_name"
    transfer "$rpm" "rpm/$rpm_group/upload?sign=true" "$route" "$signed"
    python3 "$(dirname "${BASH_SOURCE[0]}")/compare-rpm-content.py" "$rpm" "$signed"
    mkdir "$work/rpmdb"
    rpmkeys --dbpath "$work/rpmdb" --import "$work/rpm.key"
    rpmkeys --dbpath "$work/rpmdb" --checksig --verbose "$signed" | tee "$work/rpm-check"
    grep -Eq 'Signature.*: OK' "$work/rpm-check" || fail 'The served RPM lacks a verified signature.'
    record "$signed" "$route"
    if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
        printf 'rpm_url=%s/%s\nrpm_name=%s\nrpm_sha256=%s\n' \
            "$registry" "$route" "${signed##*/}" "$(sha256sum "$signed" | cut -d' ' -f1)" >> "$GITHUB_OUTPUT"
    fi

    route="arch/$arch_repo/x86_64/$arch_name"
    transfer "$arch" "arch/$arch_repo" "$route" "$verified/$stem.pkg.tar.zst"
    cmp "$arch" "$verified/$stem.pkg.tar.zst"
    arch_sig="$work/package.sig"
    "${public[@]}" --fail --output "$arch_sig" "$registry/$route.sig"
    gpg --batch --import "$work/arch.key"
    gpg --batch --verify "$arch_sig" "$verified/$stem.pkg.tar.zst"
    record "$verified/$stem.pkg.tar.zst" "$route"

    route="generic/getbible/$version/$stem.tar.gz"
    transfer "$assets/$stem.tar.gz" "$route" "$route" "$verified/$stem.tar.gz"
    cmp "$assets/$stem.tar.gz" "$verified/$stem.tar.gz"
    record "$verified/$stem.tar.gz" "$route"
    cp "$work"/{rpm,arch}.key "$verified/"
}

verify_native() {
    [[ $EUID == 0 ]] || fail 'Use a disposable root container to validate native installation.'
    local fingerprint
    case "$target" in
        fedora44)
            verify_input "$stem.rpm"
            fingerprint=$(registry_key rpm)
            local key=/etc/pki/rpm-gpg/getbible-vdm.key
            install -m 0644 "$work/rpm.key" "$key"
            cat > /etc/yum.repos.d/vdm-getbible.repo <<REPO
[vdm-getbible]
name=getBible
baseurl=$registry/rpm/$rpm_group
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=file://$key
REPO
            dnf -y --refresh install --from-repo=vdm-getbible "getbible-$native_version.x86_64"
            [[ "$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}' getbible)" == "$native_version.x86_64" ]]
            # Compare package-owned files on disk with the exact tested GitHub RPM.
            rpm --verify --noscripts --package "$assets/$stem.rpm"
            ;;
        arch)
            verify_input "$stem.pkg.tar.zst"
            fingerprint=$(registry_key arch)
            pacman-key --init
            pacman-key --populate archlinux
            pacman-key --add "$work/arch.key"
            pacman-key --lsign-key "$fingerprint"
            cat >> /etc/pacman.conf <<REPO

[getbible-$arch_repo]
SigLevel = Required
Server = $registry/arch/$arch_repo/\$arch
REPO
            pacman --noconfirm -Syu "getbible-$arch_repo/getbible"
            [[ "$(pacman -Q getbible)" == "getbible $arch_version" ]]
            cmp "$assets/$stem.pkg.tar.zst" "/var/cache/pacman/pkg/$arch_name"
            ;;
        *) usage ;;
    esac
    [[ -x /usr/bin/getbible && -f /usr/share/applications/life.getbible.mobile.desktop ]]
    printf 'Verified %s installation from the signed %s repository (key %s).\n' "$tag" "$target" "$fingerprint"
}

case "$mode" in publish) publish ;; verify) verify_native ;; esac
