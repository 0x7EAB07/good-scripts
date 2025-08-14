#!/bin/bash

# Git Create PR: Generic Pull Request Creator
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

print_help() {
    echo -e "${PURPLE}Git Create PR - Generic Pull Request Creator${NC}"
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -f, --from BRANCH     Source branch (default: current branch)"
    echo "  -t, --to BRANCH       Target branch (required)"
    echo "  -p, --preset NAME     Use a preset configuration:"
    echo "                        - dev-staging: development -> staging"
    echo "                        - staging-main: staging -> main"
    echo "                        - current-dev: current -> development"
    echo "  -T, --title TITLE     Custom PR title"
    echo "  -b, --body BODY       Custom PR body"
    echo "  -w, --web             Open PR in browser after creation"
    echo "  -y, --yes             Skip all prompts (non-interactive)"
    echo "  -h, --help            Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 --preset dev-staging"
    echo "  $0 --from feature/new-feature --to development"
    echo "  $0 --from development --to staging --title 'Release v1.2.0'"
    echo ""
}

# Parse command line arguments
FROM_BRANCH=""
TO_BRANCH=""
PRESET=""
CUSTOM_TITLE=""
CUSTOM_BODY=""
OPEN_WEB=false
SKIP_PROMPTS=false

while [[ $# -gt 0 ]]; do
    case $1 in
        -f|--from)
            FROM_BRANCH="$2"
            shift 2
            ;;
        -t|--to)
            TO_BRANCH="$2"
            shift 2
            ;;
        -p|--preset)
            PRESET="$2"
            shift 2
            ;;
        -T|--title)
            CUSTOM_TITLE="$2"
            shift 2
            ;;
        -b|--body)
            CUSTOM_BODY="$2"
            shift 2
            ;;
        -w|--web)
            OPEN_WEB=true
            shift
            ;;
        -y|--yes)
            SKIP_PROMPTS=true
            shift
            ;;
        -h|--help)
            print_help
            exit 0
            ;;
        *)
            print_error "Unknown option: $1"
            print_help
            exit 1
            ;;
    esac
done

# Handle presets
case $PRESET in
    "dev-staging")
        FROM_BRANCH="development"
        TO_BRANCH="staging"
        ;;
    "staging-main")
        FROM_BRANCH="staging"
        TO_BRANCH="main"
        ;;
    "current-dev")
        FROM_BRANCH=""
        TO_BRANCH="development"
        ;;
    "")
        # No preset, use provided arguments
        ;;
    *)
        print_error "Unknown preset: $PRESET"
        print_error "Available presets: dev-staging, staging-main, current-dev"
        exit 1
        ;;
esac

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

# Get current branch if FROM_BRANCH is not specified
if [ -z "$FROM_BRANCH" ]; then
    FROM_BRANCH=$(git branch --show-current)
fi

# Validate TO_BRANCH is provided
if [ -z "$TO_BRANCH" ]; then
    print_error "Target branch is required. Use --to BRANCH or --preset NAME"
    print_help
    exit 1
fi

print_status "Creating PR: $FROM_BRANCH -> $TO_BRANCH"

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
CURRENT_BRANCH=$(git branch --show-current)
if [ "$CURRENT_BRANCH" != "$FROM_BRANCH" ] && [ "$SKIP_PROMPTS" = false ]; then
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
    if [ "$SKIP_PROMPTS" = false ]; then
        print_warning "You have uncommitted changes in your working directory."
        read -p "Do you want to continue anyway? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            print_status "Please commit or stash your changes first."
            exit 1
        fi
    else
        print_warning "Uncommitted changes detected, continuing anyway..."
    fi
fi

# Check if source is ahead of target
FROM_COMMIT=$(git rev-parse $FROM_BRANCH)
TO_COMMIT=$(git rev-parse $TO_BRANCH)

if [ "$FROM_COMMIT" = "$TO_COMMIT" ]; then
    print_warning "Source and target branches are at the same commit."
    if [ "$SKIP_PROMPTS" = false ]; then
        read -p "Do you want to continue anyway? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            print_status "No changes to merge."
            exit 1
        fi
    fi
fi

# Check if PR already exists
if gh pr list --base $TO_BRANCH --head $FROM_BRANCH --json number --jq '.[0].number' | grep -q .; then
    print_warning "A pull request from $FROM_BRANCH to $TO_BRANCH already exists."
    if [ "$SKIP_PROMPTS" = false ]; then
        read -p "Do you want to view the existing PR? (y/N): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            gh pr list --base $TO_BRANCH --head $FROM_BRANCH
            exit 0
        fi
    fi
fi

# Create the pull request
print_status "Creating pull request from $FROM_BRANCH to $TO_BRANCH..."

# Generate PR title
if [ -n "$CUSTOM_TITLE" ]; then
    PR_TITLE="$CUSTOM_TITLE"
else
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
fi

# Generate PR body
if [ -n "$CUSTOM_BODY" ]; then
    PR_BODY="$CUSTOM_BODY"
else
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
fi

# Create the PR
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
    
    # Open in browser if requested
    if [ "$OPEN_WEB" = true ] || ([ "$SKIP_PROMPTS" = false ] && read -p "Do you want to open the PR in your browser? (y/N): " -n 1 -r && echo && [[ $REPLY =~ ^[Yy]$ ]]); then
        gh pr view --web
    fi
else
    print_error "Failed to create pull request."
    exit 1
fi
