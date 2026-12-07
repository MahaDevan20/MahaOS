// MahaShell theme — the same palette as the Kitty and Hyprland configs.
// Imported as `import "Theme.js" as Theme` by every QML file.
.pragma library

var bg        = "#101820"
var bgAlt     = "#182430"
var bgHover   = "#22303f"
var fg        = "#e6edf3"
var dim       = "#8fa3b3"
var accent    = "#23ebd1"
var accentDark= "#1b6b7a"
var danger    = "#ff5f6d"
var ok        = "#4ee38b"
var warn      = "#f5c542"

var radius     = 8
var barHeight  = 34
var panelWidth = 380
var font       = "Noto Sans"
var monoFont   = "JetBrainsMono Nerd Font"

// Glyphs for the controls the shell owns (Nerd Font private-use area).
// Themed icon names were tried first and are a trap: Quickshell.iconPath()
// returned "" for every name under both Adwaita and Papirus on the live ISO
// (Qt found no icon theme at all), which left every status button blank.
// A glyph only depends on the font the package ships.
var glyphLogo     = "\uF17C"  // nf-fa-linux
var glyphWifi     = "\uF1EB"  // nf-fa-wifi
var glyphWifiOff  = "\uF05E"  // nf-fa-ban
var glyphBt       = "\uF293"  // nf-fa-bluetooth_b
var glyphVolume   = "\uF028"  // nf-fa-volume_up
var glyphMuted    = "\uF026"  // nf-fa-volume_off
var glyphBright   = "\uF185"  // nf-fa-sun_o
var glyphBattery  = "\uF240"  // nf-fa-battery_full
var glyphBatteryL = "\uF242"  // nf-fa-battery_half
var glyphLock     = "\uF023"  // nf-fa-lock
var glyphLogout   = "\uF08B"  // nf-fa-sign_out
var glyphReboot   = "\uF021"  // nf-fa-refresh
var glyphPower    = "\uF011"  // nf-fa-power_off
var glyphCamera   = "\uF030"  // nf-fa-camera
var glyphRecord   = "\uF111"  // nf-fa-circle
var glyphVideo    = "\uF03D"  // nf-fa-video_camera
var glyphClip     = "\uF0C5"  // nf-fa-files_o
var glyphBell     = "\uF0F3"  // nf-fa-bell
var glyphImage    = "\uF03E"  // nf-fa-picture_o
