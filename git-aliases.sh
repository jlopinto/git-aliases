# Interactive confirmation prompt helper
confirm() {
    read -r -p "${1:-Are you sure? [y/N]} " response
    case "$response" in
    [yY][eE][sS] | [yY])
        true
        ;;
    *)
        false
        ;;
    esac
}

# --- Functions ---

# Clean git branch list with custom formatting
gb() {
    if [ $# -eq 0 ]; then
        git for-each-ref --sort=-committerdate refs/heads --format='%(authordate:short) %(color:red)%(objectname:short) %(color:yellow)%(refname:short)%(color:reset)%(if)%(upstream)%(then) %(upstream:lstrip=3) %(upstream:track)%(end) - %(color:green)%(committerdate:relative)%(color:reset)'
    else
        git branch "$@"
    fi
}

# Show files modified compared to the base branch
# Usage: gbreport [base]
gbreport() {
  local base="${1:-main}"
  git diff --name-only "$base"...HEAD
}

# Shrink the current branch by squashing all commits into one
# Optionally specify the base branch to compare against (default: auto-detected main/master)
gshrink() {
    if [ -z "$1" ]; then
        # Auto-detect default branch: prefer main, fallback to master
        if git show-ref --verify --quiet refs/heads/main; then
            base_branch="main"
        elif git show-ref --verify --quiet refs/heads/master; then
            base_branch="master"
        else
            echo "Error: Neither 'main' nor 'master' branch found"
            return 1
        fi
    else
        base_branch="$1"
    fi
    commits_range="$(git merge-base "$base_branch" HEAD)..HEAD"
    count=$(git rev-list --count $commits_range)
    commit_msgs=$(git log --reverse --pretty=format:'- %s' $commits_range)
    full_msg="Squash $count commit(s):\n$commit_msgs"
    git reset --soft "$(git merge-base "$base_branch" HEAD)" &&
        git commit --edit -m "$full_msg" --no-verify
}

# --- Aliases ---

# Status & Remote Updates
alias gs='git status'
alias gru='git fetch --all --prune && git status'

# Pull & Push
alias gpr='git pull --rebase'
# Auto-detect main/master for pull rebase
gprom() {
    if git show-ref --verify --quiet refs/remotes/origin/main; then
        git pull --rebase origin main
    elif git show-ref --verify --quiet refs/remotes/origin/master; then
        git pull --rebase origin master
    else
        echo "Error: Neither 'origin/main' nor 'origin/master' found"
        return 1
    fi
}

alias gpros='git pull --rebase origin staging'
alias gpf='git push --force-with-lease'
alias gpfn='git push --force-with-lease --no-verify'

# Commit & Checkout
alias gc="git commit"
alias gcm="git commit -eF .git/COMMIT_MSG"
alias gcn="git commit --no-verify"
alias gca="git commit --amend"
alias gco='git checkout'
alias gcop='gco -p'

# Stash
alias gst='git stash'
alias gstp='git stash pop'
alias gstl='git stash list'

# Reset
alias grh='git reset HEAD'
alias grH='git reset --hard HEAD'
alias grHO='confirm "Do you really want to hard reset this branch ? [y/N]" && git reset --hard origin/$(git symbolic-ref --short HEAD)'

# Add
alias gap='git add -p'
alias ga='git add'
alias gaa='git add -A'
alias gau='git add -u'

# Quick Workflows
alias gqp='gau && gc --amend -C HEAD --no-verify && gpf --no-verify'
alias gwip='gaa && gc -m "WIP" --no-verify'

# Logs
alias gl="git log --graph --pretty=format:'%C(cyan)%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(magenta)<%an>%Creset' --abbrev-commit --date=relative"
alias glme="git log --author='$(git config --get user.name)' --graph --pretty=format:'%C(cyan)%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cd) %C(magenta)<%an>%Creset' --abbrev-commit --date=short"

# Branch Cleanup
# Delete local branches whose upstream is gone, removing their worktree first.
# A branch whose worktree cannot be removed is kept, and listed at the end with the reason.
unalias gone 2>/dev/null
gone() {
    local main branch track wt owned err blocked=""
    main=$(git worktree list --porcelain | awk 'NR==1{print $2}')
    while IFS='|' read -r branch track wt; do
        [ "$track" = "[gone]" ] || continue
        if [ -n "$wt" ]; then
            if [ "$wt" = "$main" ]; then
                blocked+=$'\n'"- $branch: checked out in the main worktree, switch to another branch first"
                continue
            fi
            # Checked before removing: git would delete part of the worktree, then stop on these files.
            owned=$(find "$wt" ! -user "$(id -u)" -prune -print 2>/dev/null | head -5)
            if [ -n "$owned" ]; then
                blocked+=$'\n'"- $branch: $wt holds files you do not own (first ones below), fix their owner then run gone again"
                blocked+=$'\n'$(printf '%s\n' "$owned" | sed 's/^/    /')
                continue
            fi
            if ! err=$(git worktree remove "$wt" 2>&1); then
                blocked+=$'\n'"- $branch: $err"
                continue
            fi
        fi
        git branch -D "$branch"
    done < <(git for-each-ref --format='%(refname:short)|%(upstream:track)|%(worktreepath)' refs/heads)

    if [ -n "$blocked" ]; then
        echo "Not deleted:$blocked" >&2
        return 1
    fi
}
