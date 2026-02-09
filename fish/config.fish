source /usr/share/cachyos-fish-config/cachyos-config.fish

# overwrite greeting
# potentially disabling fastfetch
#function fish_greeting
#    # smth smth
#end

zoxide init fish | source

fish_add_path /home/nick/.spicetify

# opencode
fish_add_path /home/nick/.opencode/bin

[ -s "/home/nick/.jabba/jabba.fish" ]; and source "/home/nick/.jabba/jabba.fish"
