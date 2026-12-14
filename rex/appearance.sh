#!/bin/zsh
set -eu

domain=com.superlogical.rex
theme="GitHub Dark"
theme_file="/Applications/Ghostty.app/Contents/Resources/ghostty/themes/$theme"

if (( $# != 1 )); then
    echo "Usage: $0 <Rex Mac client ID> (see rex client list)" >&2
    exit 1
fi

rex -C "$1" do client.setting.terminal.typography.font "value=JetBrains Mono"
rex -C "$1" do client.setting.terminal.typography.size value=13
if ! rex -C "$1" do client.theme.change "name=$theme"; then
    rex -C "$1" do client.theme.import "path=$theme_file"
fi

defaults write "$domain" Workspace.experiments.isAdvancedAppearanceEnabled -bool true
defaults write "$domain" Workspace.usesAdvancedCustomization -bool true
defaults write "$domain" Workspace.interfaceStyle -string classic
defaults write "$domain" Workspace.showsSpecularHighlights -bool false
defaults write "$domain" Workspace.windowTransparencyPercent -int 20
defaults write "$domain" Workspace.windowBlurPercent -int 100
defaults write "$domain" Workspace.windowSaturationPercent -int 100
defaults write "$domain" Workspace.windowBrightnessPercent -int 100

echo "Restart Rex to pick up window appearance preferences."
