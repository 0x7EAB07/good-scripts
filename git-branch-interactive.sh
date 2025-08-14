#!/bin/bash

# Copyright (c) 2025 0x7EAB07
# MIT License - See https://mit-license.org/

# Function to handle menu selection
select_option() {
    # Initialize variables
    local selected=0
    local options=("$@")

    # Hide cursor
    tput civis

    # Function to print menu
    print_menu() {
        local idx=0
        echo "Select branch type:"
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

# Get first name of the git user
user_full_name=$(git config user.name)
if [ -z "$user_full_name" ]; then
    echo "Error: Git user name not configured."
    echo "Set it using: git config user.name \"Your Name\""
    exit 1
fi
first_name=$(echo "$user_full_name" | awk '{print $1}')

# Array of valid branch types
branch_types=("feature" "fix" "chore" "docs" "style" "refactor" "perf" "test" "build" "ci" "revert")

# Show menu and get selection
select_option "${branch_types[@]}"
selected_type="${branch_types[$?]}"

echo -e "\nSelected type: $selected_type"

# Get branch description
while true; do
    read -p "Enter branch title: " description
    if [ ! -z "$description" ]; then
        break
    else
        echo "Title cannot be empty. Please try again."
    fi
done

# Format the description for a branch name (lowercase, replace spaces with hyphens)
formatted_description=$(echo "$description" | tr '[:upper:]' '[:lower:]' | tr ' ' '-')

# Construct the full branch name
branch_name="$first_name/$selected_type/$formatted_description"

# Show the final branch name and confirm
echo -e "\nFinal branch name:"
echo "$branch_name"
read -p "Create branch with this name? (y/N): " confirm

if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
    echo "Branch creation cancelled."
    exit 1
fi

# Try to create the branch
if ! git checkout -b "$branch_name"; then
    echo "Branch creation failed."
    exit 1
fi

echo "Branch '$branch_name' created successfully!"
echo "You are now on the new branch."
