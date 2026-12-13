
# --- pi-container: Prompt, Farben und Aliase für interaktive Shells ---
# Die Bash-Befehle, die pi ausführt, laufen nicht interaktiv und lesen diese Datei nicht.

if [ -r /usr/lib/git-core/git-sh-prompt ]; then
  . /usr/lib/git-core/git-sh-prompt
  __pi_git() { __git_ps1 " (%s)"; }
else
  __pi_git() { :; }
fi

PS1='\[\e[1;36m\]pi\[\e[0m\] \[\e[34m\]\w\[\e[33m\]$(__pi_git)\[\e[0m\] \$ '

alias ls='ls --color=auto'
alias ll='ls -lah --color=auto'
alias grep='grep --color=auto'
alias tree='tree -C'
