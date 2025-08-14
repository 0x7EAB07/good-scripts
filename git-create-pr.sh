#!/bin/bash

# Copyright (c) 2025 0x7EAB07
# MIT License - See https://mit-license.org/

# Git Create PR: Interactive Pull Request Creator
# Creates a pull request between any two branches using GitHub CLI

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to handle menu selection (same as other scripts)
select_option() {
    # Initialize variables
    local selected=0
    local options=("$@")

    # Hide cursor
    tput civis

    # Function to print menu
    print_menu() {
        local idx=0
        for item in "${options[@]}"; do
            if [ $idx -eq $selected ]; then
                echo "❯ $item"
            else
                echo "  $item"
            fi
            ((idx++))
        done
    }

    # Clear screen helper
    clear_menu() {
        printf "\033[%dA" $((${#options[@]} + 1)) # move cursor up
        printf "\033[J" # clear from cursor to end of screen
    }

    # Print initial menu
    print_menu

    # Handle key input
    while true; do
        read -rsn1 key # get 1 character
        case "$key" in
            $'\x1B') # ESC sequence
                read -rsn2 key
                case "$key" in
                    "[A") # Up arrow
                        if [ $selected -gt 0 ]; then
                            ((selected--))
                            clear_menu
                            print_menu
                        fi
                        ;;
                    "[B") # Down arrow
                        if [ $selected -lt $((${#options[@]}-1)) ]; then
                            ((selected++))
                            clear_menu
                            print_menu
                        fi
                        ;;
                esac
                ;;
            "") # Enter key
                tput cnorm # Show cursor
                return $selected
                ;;
        esac
    done
}

# Check if gh CLI is installed
if ! command -v gh &> /dev/null; then
    print_error "GitHub CLI (gh) is not installed. Please install it first."
    print_status "Visit: https://cli.github.com/ for installation instructions"
    exit 1
fi

# Check if we're in a git repository
if ! git rev-parse --git-dir > /dev/null 2>&1; then
    print_error "Not in a git repository. Please run this script from a git repository."
    exit 1
fi

# Check if gh is authenticated
if ! gh auth status &> /dev/null; then
    print_error "GitHub CLI is not authenticated. Please run 'gh auth login' first."
    exit 1
fi

# Get current branch
CURRENT_BRANCH=$(git branch --show-current)
print_status "Current branch: $CURRENT_BRANCH"

# Array of preset options
preset_options=(
    "current → development (feature to dev)"
    "development → staging (dev to staging)"
    "staging → main (release to production)"
    "custom branches..."
)

# Show menu and get selection
echo "Select pull request type:"
select_option "${preset_options[@]}"
selected_preset=$?

# Handle preset selection
case $selected_preset in
    0) # current → development
        FROM_BRANCH="$CURRENT_BRANCH"
        TO_BRANCH="development"
        PRESET="current-dev"
        ;;
    1) # development → staging
        FROM_BRANCH="development"
        TO_BRANCH="staging"
        PRESET="dev-staging"
        ;;
    2) # staging → main
        FROM_BRANCH="staging"
        TO_BRANCH="main"
        PRESET="staging-main"
        ;;
    3) # custom branches
        echo -e "\nEnter custom branch configuration:"
        read -p "From branch (default: $CURRENT_BRANCH): " custom_from
        FROM_BRANCH="${custom_from:-$CURRENT_BRANCH}"
        
        read -p "To branch: " custom_to
        if [ -z "$custom_to" ]; then
            print_error "Target branch is required."
            exit 1
        fi
        TO_BRANCH="$custom_to"
        PRESET="custom"
        ;;
esac

echo -e "\nSelected: $FROM_BRANCH → $TO_BRANCH"

# Check if source branch exists
if ! git show-ref --verify --quiet refs/heads/$FROM_BRANCH; then
    print_error "Source branch '$FROM_BRANCH' does not exist."
    exit 1
fi

# Check if target branch exists
if ! git show-ref --verify --quiet refs/heads/$TO_BRANCH; then
    print_error "Target branch '$TO_BRANCH' does not exist."
    exit 1
fi

# Check if we're on the source branch
if [ "$CURRENT_BRANCH" != "$FROM_BRANCH" ]; then
    print_warning "You're not on the source branch. Current: $CURRENT_BRANCH, Source: $FROM_BRANCH"
    read -p "Do you want to switch to $FROM_BRANCH branch? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        print_status "Switching to $FROM_BRANCH branch..."
        git checkout $FROM_BRANCH
        print_success "Switched to $FROM_BRANCH branch"
    fi
fi

# Check if there are uncommitted changes
if ! git diff-index --quiet HEAD --; then
    print_warning "You have uncommitted changes in your working directory."
    read -p "Do you want to continue anyway? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_status "Please commit or stash your changes first."
        exit 1
    fi
fi

# Check if source is ahead of target
FROM_COMMIT=$(git rev-parse $FROM_BRANCH)
TO_COMMIT=$(git rev-parse $TO_BRANCH)

if [ "$FROM_COMMIT" = "$TO_COMMIT" ]; then
    print_warning "Source and target branches are at the same commit."
    read -p "Do you want to continue anyway? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_status "No changes to merge."
        exit 1
    fi
fi

# Check if PR already exists
if gh pr list --base $TO_BRANCH --head $FROM_BRANCH --json number --jq '.[0].number' | grep -q .; then
    print_warning "A pull request from $FROM_BRANCH to $TO_BRANCH already exists."
    read -p "Do you want to view the existing PR? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        gh pr list --base $TO_BRANCH --head $FROM_BRANCH
        exit 0
    fi
fi

# PR title options
title_options=(
    "Auto-generated title"
    "Custom title..."
)

echo -e "\nSelect PR title:"
select_option "${title_options[@]}"
title_choice=$?

case $title_choice in
    0) # Auto-generated title
        case $PRESET in
            "dev-staging")
                PR_TITLE="Merge development into staging"
                ;;
            "staging-main")
                PR_TITLE="Release: Merge staging into main"
                ;;
            "current-dev")
                PR_TITLE="Merge $FROM_BRANCH into development"
                ;;
            *)
                PR_TITLE="Merge $FROM_BRANCH into $TO_BRANCH"
                ;;
        esac
        ;;
    1) # Custom title
        read -p "Enter custom PR title: " PR_TITLE
        if [ -z "$PR_TITLE" ]; then
            print_error "PR title cannot be empty."
            exit 1
        fi
        ;;
esac

echo -e "\nPR Title: $PR_TITLE"

# PR body options
body_options=(
    "Auto-generated body with commits"
    "Custom body..."
)

echo -e "\nSelect PR body:"
select_option "${body_options[@]}"
body_choice=$?

case $body_choice in
    0) # Auto-generated body
        # Get commit messages for the PR body
        COMMIT_MESSAGES=$(git log $TO_BRANCH..$FROM_BRANCH --oneline --no-merges | head -10)
        
        case $PRESET in
            "dev-staging")
                PR_BODY="## Development to Staging

This PR merges changes from \`development\` into \`staging\` for testing.

### Recent commits:
\`\`\`
$COMMIT_MESSAGES
\`\`\`

### Checklist
- [ ] Code reviewed
- [ ] Tests passing
- [ ] Documentation updated
- [ ] No breaking changes"
                ;;
            "staging-main")
                PR_BODY="## Release: Staging to Main

This PR releases changes from \`staging\` into \`main\`.

### Recent commits:
\`\`\`
$COMMIT_MESSAGES
\`\`\`

### Release Checklist
- [ ] All tests passing
- [ ] Code reviewed and approved
- [ ] Documentation updated
- [ ] No breaking changes
- [ ] Release notes updated
- [ ] Version bumped"
                ;;
            "current-dev")
                PR_BODY="## Feature to Development

This PR merges feature branch \`$FROM_BRANCH\` into \`development\`.

### Recent commits:
\`\`\`
$COMMIT_MESSAGES
\`\`\`

### Checklist
- [ ] Code reviewed
- [ ] Tests passing
- [ ] Feature complete
- [ ] No breaking changes"
                ;;
            *)
                PR_BODY="## Merge $FROM_BRANCH into $TO_BRANCH

This PR merges changes from \`$FROM_BRANCH\` into \`$TO_BRANCH\`.

### Recent commits:
\`\`\`
$COMMIT_MESSAGES
\`\`\`

### Checklist
- [ ] Code reviewed
- [ ] Tests passing
- [ ] Documentation updated
- [ ] No breaking changes"
                ;;
        esac
        ;;
    1) # Custom body
        echo "Enter custom PR body (press Enter twice to finish):"
        PR_BODY=""
        while IFS= read -r line; do
            if [ -z "$line" ] && [ -z "$PR_BODY" ]; then
                break
            fi
            if [ -z "$PR_BODY" ]; then
                PR_BODY="$line"
            else
                PR_BODY="$PR_BODY"$'\n'"$line"
            fi
        done
        if [ -z "$PR_BODY" ]; then
            print_error "PR body cannot be empty."
            exit 1
        fi
        ;;
esac

# Show final configuration
echo -e "\nFinal configuration:"
echo "From: $FROM_BRANCH"
echo "To: $TO_BRANCH"
echo "Title: $PR_TITLE"
echo -e "Body preview:\n$PR_BODY"

read -p "Create pull request with this configuration? (y/N): " -n 1 -r
echo

if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Pull request creation cancelled."
    exit 1
fi

# Create the pull request
print_status "Creating pull request from $FROM_BRANCH to $TO_BRANCH..."

PR_URL=$(gh pr create \
    --base $TO_BRANCH \
    --head $FROM_BRANCH \
    --title "$PR_TITLE" \
    --body "$PR_BODY" \
    --json url \
    --jq '.[0].url')

if [ $? -eq 0 ]; then
    print_success "Pull request created successfully!"
    print_status "PR URL: $PR_URL"
    
    # Ask if user wants to open the PR in browser
    read -p "Do you want to open the PR in your browser? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        gh pr view --web
    fi
else
    print_error "Failed to create pull request."
    exit 1
fi
