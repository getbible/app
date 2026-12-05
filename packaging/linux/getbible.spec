Name:           getbible
Version:        %{getbible_version}
Release:        %{getbible_release}
Summary:        getBible native Scripture reader
License:        GPL-3.0-only
URL:            https://getbible.net/
ExclusiveArch:  x86_64
Requires:       gtk3, sqlite-libs, libstdc++, libepoxy, mesa-libEGL, mesa-libGL, xdg-utils
# The Flutter engine, AOT code and plugins are private to this application.
AutoReqProv:    no
%global debug_package %{nil}
%global __os_install_post %{nil}

%description
Read and study Scripture with private notes and markings.

%install
mkdir -p "%{buildroot}"
cp -a "%{getbible_payload}/opt" "%{getbible_payload}/usr" "%{buildroot}/"

%files
/opt/getbible
/usr/bin/getbible
/usr/share/applications/life.getbible.mobile.desktop
/usr/share/icons/hicolor/512x512/apps/life.getbible.mobile.png
