#!/usr/bin/env bash
# Run as root inside a clean target distribution container. The argument is the
# tested release DEB, mounted read-only. All registry requests are anonymous.
set -euo pipefail

if [[ $# != 1 || ! -r $1 || $EUID != 0 ]]; then
    echo "Usage (as root): $0 <tested-getbible.deb>" >&2
    exit 2
fi
tested=$(realpath -- "$1")
: "${APT_SUITE:?Set the target feed suite}" "${VDM_PACKAGES_URL:?Set the registry origin}"
. /etc/os-release
suite=${APT_SUITE%-preview}
[[ "$suite" == "$VERSION_CODENAME" && "$(dpkg --print-architecture)" == amd64 ]]
[[ "$(dpkg-deb -f "$tested" Package)" == getbible && "$(dpkg-deb -f "$tested" Architecture)" == amd64 ]]
version=$(dpkg-deb -f "$tested" Version)
registry=${VDM_PACKAGES_URL%/}
[[ "$registry" =~ ^https://[[:alnum:].-]+(:[0-9]+)?$ ]]
feed="$registry/api/packages/getBible/debian"
keyring=/etc/apt/keyrings/getbible.asc
source_file=/etc/apt/sources.list.d/getbible.sources
fingerprint=588F09B0F298AB9F4C95524905DB97D4B93E1C04
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y --no-install-recommends ca-certificates curl gnupg
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
curl --fail --silent --show-error "$feed/repository.key" -o repository.asc
# Require exactly the reviewed primary key, including when an export has subkeys.
primary=$(gpg --batch --show-keys --with-colons repository.asc |
    awk -F: '$1 == "pub" { want = 1 } want && $1 == "fpr" { print $10; want = 0 }')
[[ "$primary" == "$fingerprint" ]] || { echo "Unexpected GetBible APT signing key: $primary" >&2; exit 1; }
install -D -m 0644 repository.asc "$keyring"
cat > "$source_file" <<SOURCE
Types: deb
URIs: $feed
Suites: $APT_SUITE
Components: main
Architectures: amd64
Signed-By: $keyring
SOURCE

# Restrict discovery and downloads to the new feed. Keep distro sources enabled
# when installing so APT can resolve GTK and other runtime dependencies.
feed_only=(-o "Dir::Etc::sourcelist=$source_file" -o Dir::Etc::sourceparts=-)
apt-get "${feed_only[@]}" -o APT::Get::List-Cleanup=false -o APT::Update::Error-Mode=any update
apt-cache "${feed_only[@]}" policy getbible
versions=$(apt-cache "${feed_only[@]}" madison getbible | awk '{ print $3 }')
previous=''
for candidate in $versions; do
    if dpkg --compare-versions "$candidate" lt "$version" &&
        { [[ -z "$previous" ]] || dpkg --compare-versions "$candidate" gt "$previous"; }; then
        previous=$candidate
    fi
done

apt-get "${feed_only[@]}" download "getbible=$version"
downloads=(*.deb)
[[ ${#downloads[@]} == 1 && -f ${downloads[0]} ]]
cmp -- "$tested" "${downloads[0]}"
if [[ -n "$previous" ]]; then
    apt-get install -y "getbible=$previous"
    [[ "$(dpkg-query -W -f='${Version}' getbible)" == "$previous" ]]
    apt-get install --only-upgrade -y "getbible=$version"
else
    echo "No earlier version in $APT_SUITE; checking first installation."
    apt-get install -y "getbible=$version"
fi
[[ "$(dpkg-query -W -f='${Version}' getbible)" == "$version" ]]
test -x /opt/getbible/getbible
echo "Verified getbible $version from $APT_SUITE on $ID $VERSION_ID."
