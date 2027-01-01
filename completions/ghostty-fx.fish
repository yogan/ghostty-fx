# Tab completion of ghostty-fx in fish: the presets by name, and what each
# command takes. Link it into ~/.config/fish/completions.

# the presets, or the variants of the one at hand, by id alone: fish's menu knows no
# headings, so what is explained there is a command, and a bare name a preset
function __ghostty_fx_list
    ghostty-fx list $argv 2>/dev/null | string match -r '^\S+'
end

# the pictures of one's own for the preset at hand: "* " is before the one picked
function __ghostty_fx_pictures
    ghostty-fx wallpaper 2>/dev/null | string match -rg '^[* ] (.+)$'
end

function __ghostty_fx_command
    set -l words (commandline -xpc)
    test (count $words) -eq 1
end

# after one of these commands, and nothing else
function __ghostty_fx_after
    set -l words (commandline -xpc)
    test (count $words) -eq 2; and contains -- $words[2] $argv
end

complete -c ghostty-fx -f
complete -c ghostty-fx -s h -l help -d 'All commands, explained'

# short, so that the menu has room for more than one column; without power and
# display, which Hammerspoon tells
complete -c ghostty-fx -n __ghostty_fx_command -k -a '
    next\t"next preset"
    prev\t"previous preset"
    toggle\t"effects off / back on"
    off\t"effects off"
    list\t"all presets"
    variant\t"next or by name"
    wallpaper\t"your own pictures"
    fonts\t"on, off, install"
    desktop\t"wallpapers on, off"
    theme\t"refresh app colors"
    version\t"edited or pushed"
    parts\t"leave parts out"'
# last, as -k puts what comes last on top
complete -c ghostty-fx -n __ghostty_fx_command -k -a '(__ghostty_fx_list)'

complete -c ghostty-fx -n '__ghostty_fx_after list' -a variants -d 'of this preset'
complete -c ghostty-fx -n '__ghostty_fx_after variant wallpaper' -a next -d 'the next one'
complete -c ghostty-fx -n '__ghostty_fx_after variant wallpaper' -a prev -d 'the previous one'
complete -c ghostty-fx -n '__ghostty_fx_after variant' -a auto -d 'forget the one picked'
complete -c ghostty-fx -n '__ghostty_fx_after variant' -a '(__ghostty_fx_list variants)'
complete -c ghostty-fx -n '__ghostty_fx_after wallpaper' -a auto -d 'another at each switch'
complete -c ghostty-fx -n '__ghostty_fx_after wallpaper' -a '(__ghostty_fx_pictures)'
complete -c ghostty-fx -n '__ghostty_fx_after fonts desktop' -a 'on off'
complete -c ghostty-fx -n '__ghostty_fx_after fonts' -a install -d 'all that are missing'
complete -c ghostty-fx -n '__ghostty_fx_after version' -a 'edited pushed'
complete -c ghostty-fx -n '__ghostty_fx_after parts' -a 'next prev toggle off'
complete -c ghostty-fx -n '__ghostty_fx_after power' -a 'ac battery'
complete -c ghostty-fx -n '__ghostty_fx_after display' -a 'dense normal'
