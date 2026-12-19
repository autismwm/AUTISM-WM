pkgname=autism-wm
pkgver=1.2.0
pkgrel=1
pkgdesc='Sensory-configurable X11 window manager'
arch=('x86_64')
license=('custom')
depends=('libx11' 'cairo' 'gtk3' 'glib2' 'picom' 'feh' 'python' 'python-pillow' 'bash' 'kitty' 'network-manager-applet' 'pavucontrol' 'brightnessctl' 'htop' 'xdg-utils' 'util-linux')
makedepends=('zig' 'pkgconf')
source=("autism-wm-${pkgver}.tar.gz")
sha256sums=('SKIP') # local development archive; replace with updpkgsums before distribution
build() {
  cd "$srcdir/autism-wm-$pkgver"
  zig build -Doptimize=ReleaseSafe --prefix "$PWD/zig-out"
}
package() {
  cd "$srcdir/autism-wm-$pkgver"
  bash "$startdir/package-files.sh" "$pkgdir/usr" "$PWD" /usr
}
