# hn-cli opens links with a hard-coded `open`: give it helium/shim/open, which shows the loading pill at once
hn() { PATH="$HOME/Configration/helium/shim:$PATH" command hn "$@"; }
