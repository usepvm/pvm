![GitHub release](https://img.shields.io/github/v/release/usepvm/pvm)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue)
![Windows](https://img.shields.io/badge/Windows-10%2F11-blue)
[![CI](https://github.com/usepvm/pvm/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/usepvm/pvm/actions/workflows/ci.yml)

# PHP Version Manager for Windows

PVM (PHP Version Manager) is a lightweight PowerShell tool for Windows that makes it easy to install, switch, and manage multiple PHP versions.

## Table of Contents

- [Features](#features)
- [Requirements](#requirements)
- [Installation & Setup](#installation--setup)
- [Quick Start](#quick-start)
- [Usage](#usage)
  - [Automatic Version Detection](#automatic-version-detection)
  - [Managing php.ini](#manage-phpini-settings-and-extensions)
  - [Certificate Management](#certificate-management)
  - [Repair PVM Environment](#repair-pvm-environment)
  - [Check logs](#check-logs)
  - [Profiles](#manage-php-configuration-profiles)
  - [Cache](#managing-cache)
  - [Performance & User Experience](#performance--user-experience)
  - [Sound Notifications](#sound-notifications)
  - [Aliases](#command-aliases)
  - [Build Types](#build-types)
  - [Namespaced Commands](#namespaced-commands)
- [Data Storage](#data-storage)
- [Running Tests](#running-tests)
  - [Requirements](#requirements-1)
  - [Run the tests](#run-the-tests)
  - [Test Scripts](#test-scripts)
- [Contributing](#contributing)
- [Credits](#credits)
- [License](#license)

## Features

- Install and manage multiple PHP versions
- Automatic PHP version detection
- Manage php.ini settings and extensions
- PHP certificate management (CA bundle for HTTPS support, optional local certificates for development)
- Create, save, and reuse PHP configuration profiles
- Built-in cache management
- Intelligent command suggestions
- Automatic update checking and self-update support
- Built-in test runner with coverage support
- Reusable project scripts similar to npm or Composer scripts
- Responsive long-running operations with progress indicators
- Optional sound notifications for test results

## Requirements

- Windows 10 or Windows 11
- PowerShell 5.1+ or PowerShell 7+
- Internet connection for installing PHP versions and extensions

## Installation & Setup

Clone the repository, copy the environment file, run setup, and ensure the project directory is available in your PATH.

```sh
git clone https://github.com/usepvm/pvm
cd pvm
# Optional: copy and edit .env before setup. If you skip this, setup creates it from .env.example.

# Run this command to setup pvm
pvm setup

# Recreate missing directories, templates and configuration files & Fix the .env file
pvm repair
```

**Environment Configuration:**

The `.env` file lets you customize how PVM behaves. Key configuration options include:

- `SOUNDS_DISABLED` - Disable sound notifications (default: true)
- `CACHE_MAX_HOURS` - Cached available versions expiration in hours (default: 168)
- `ENABLE_UPDATE_CHECK` - Enable automatic update checks (default: true)
- `UPDATE_CHECK_INTERVAL_HOURS` - Update check interval in hours (default: 24)
- `DEFAULT_LOG_PAGE_SIZE` - Default page size for log display (default: 5)
- `INI_BACKUP_MAX_DAYS` - Maximum age of php.ini backups in days before cleanup (default: 30)
- `INI_BACKUP_KEEP_COUNT` - Number of recent php.ini backups to always keep (default: 4)

See `.env.example` for the complete list of configuration options.

## Quick Start

The commands below install PHP 8.4, switch to it, and verify the active version.

```sh
# Install PHP 8.4
pvm install 8.4

# Switch to PHP 8.4
pvm use 8.4

# Verify active version
pvm current

# List installed versions
pvm list
```

## Usage

```sh
# Display the available options
pvm help

# Display help for a specific command
pvm help <command>
# Example: pvm help setup

# PVM suggests the closest matching command if you mistype one
# Example: pvm intsall 8.4 → did you mean: install?

# Displays information about the environment including PVM version, currently active PHP version, paths, and environment variables.
pvm info [--verbose]

# Display the current PVM version
pvm version

# Display active PHP version
pvm current

# List installed PHP versions
pvm list # pvm ls

# List installed versions with 8.2 in the name
pvm list --search=<version>
# Example: pvm list --search=8.2

# List installed versions matching x86 and nts
pvm list [x86|x64] [ts|nts]
# Example: pvm list x86 nts

# Update the installed PHP versions cache
pvm list --update

# List installable PHP versions from remote source
pvm list available # pvm ls available

# List installable PHP versions from remote source matching x86 and nts
pvm list available [x86|x64] [ts|nts]
# Example: pvm list available x86 nts

# List only release or archive versions available for installation (requires 'available')
pvm list available --source=<releases|archives>
# Example: pvm list available --source=releases

# List available versions with 8.2 in the name
pvm list available --search=<version>
# Example: pvm list available --search=8.2

# Install a specific version.
pvm install <version> # pvm i <version>
# Example: pvm install 8.4 # pvm i 8.4

# Install a specific version (or multiple versions) for a specific arch & build type
pvm install <version> [version...] [x86|x64] [ts|nts] # pvm i  <version> [version...] [x86|x64] [ts|nts]
# Example: pvm install 8.4 x64 nts # pvm i 8.4 x64 nts
# Example: pvm install 8.3 8.4 x64 nts # pvm i 8.3 8.4 x64 nts
# Architecture and build type choices are mutually exclusive (choose one x86/x64 and one ts/nts value). # pvm i 8.3 8.4 x64 nts

# Install the latest available PHP version.
pvm install latest # pvm i latest

# Uninstall a specific version (or multiple versions)
pvm uninstall <version> [version...] [--yes|-y] # pvm u <version> [version...] [--yes|-y]
# Example: pvm uninstall 8.4 # pvm u 8.4
# Example: pvm uninstall 8.4 -y # pvm u 8.4 -y # Skip confirmation
# Example: pvm uninstall 8.2 8.3 8.4 # pvm u 8.2 8.3 8.4 # Uninstall multiple versions
# Example: pvm uninstall 8.2 8.3 -y # pvm u 8.2 8.3 -y # Skip confirmation for all versions

# Switch to use the specified version
pvm use <version>
# Example: pvm use 8.4

# Update PVM to the latest version from the repository
pvm update [--check]
# Example: pvm update
# Example: pvm update --check
```

### Automatic Version Detection

PVM can detect the PHP version from:

- `.php-version`
- `composer.json`

Example `.php-version`:

```text
8.4
```

Example `composer.json`:

```json
{
  "require": {
    "php": "^8.4"
  }
}
```

```sh
# Install the PHP version specified by your project.
pvm install auto # pvm i auto

# Switch to use the detected PHP version from .php-version or composer.json in your current project/directory
pvm use auto
```

### Manage php.ini settings and extensions

```sh
# Check status of multiple extensions
pvm ini status <extension> # It shows all matching extensions
# Example: pvm ini status xdebug opcache
# Example: pvm ini status sql

# Enable or disable multiple extensions
pvm ini enable <extension> # It shows all matching extensions then enables the selected one
# Example: pvm ini enable xdebug opcache
# Example: pvm ini enable sql
pvm ini disable <extension> # It shows all matching extensions then disables the selected one
# Example: pvm ini disable xdebug opcache
# Example: pvm ini disable sql

# Set or Get multiple settings values and change the status
pvm ini set <setting>=<value> [--disable] # Default is enabling the setting
pvm ini set <setting> [--disable] # It shows all matching settings then enables the selected one
# Example: pvm ini set memory_limit=512M max_file_uploads=20
# Example: pvm ini set max_input_time=60 --disable
# Example: pvm ini set memory=1G
# Example: pvm ini set memory
pvm ini get <setting> # It shows all matching settings
# Example: pvm ini get memory_limit max_file_uploads
# Example: pvm ini get memory

# Download Mozilla's trusted CA bundle and configure the active PHP version (REQUIRED for HTTPS)
pvm cert bundle
# Generate a self-signed localhost certificate and add it to PHP's trust bundle (OPTIONAL for local dev)
pvm cert local
pvm cert local myapp.test

# Install extensions from remote source
pvm ini add <extension> [--yes|-y] # It shows all matching extensions then adds the selected one (handles duplicate extension names)
# Example: pvm ini add opcache
# Example: pvm ini add opcache -y # Skip confirmation

# Remove extensions from extensions directory and ini file
pvm ini remove <extension> [--yes|-y] # It shows all matching extensions then removes the selected one
# Example: pvm ini remove opcache
# Example: pvm ini remove opcache -y # Skip confirmation

# List installed extensions
pvm ini ext

# List available extensions from remote source
pvm ini ext available

# List installed extensions with 'zip' in their name
pvm ini ext --search=<extension>
# Example: pvm ini ext --search=zip

# List available extensions with 'zip' in their name
pvm ini ext available --search=<extension>
# Example: pvm ini ext available --search=zip

# Display metadata and local installation details for extension
pvm ini ext info <extension>
# Example: pvm ini ext info sql

# Create backup of php.ini
pvm ini backup # Creates a timestamped backup of php.ini
pvm ini backup --clear # Cleans up old backups (keeps last 4, removes backups older than 30 days)

# Restore backup
pvm ini restore # PVM automatically creates php.ini backups before modifying settings or extensions. Prompts to select which backup to restore.

# Display information about the current PHP (version, path, extensions, settings)
pvm ini info

# Display information about the current PHP extensions
pvm ini info extensions

# Display information about the current PHP settings
pvm ini info settings

# Display information about the current PHP (version, path, extensions, settings) with 'cache' in their name
pvm ini info --search=<term>
# Example: pvm ini info --search=cache
```

### Certificate Management

PVM provides two distinct certificate features:

#### 1. CA Bundle (REQUIRED for HTTPS)

**Run once after installing PHP:**

```sh
pvm cert bundle
```

PHP requires a trusted CA bundle to verify TLS certificates for HTTPS requests. Without this, Composer, API calls, and package downloads may fail with SSL errors.

This command:
- Downloads Mozilla's trusted CA bundle from `https://curl.se/ca/cacert.pem`
- Saves it under PVM storage
- Configures `curl.cainfo` and `openssl.cafile` in the active PHP version's `php.ini`
- Enables HTTPS support for Composer, APIs, and secure HTTP requests

#### 2. Local Certificates (OPTIONAL for local development)

**For testing HTTPS locally:**

```sh
pvm cert local              # Generate localhost certificate
pvm cert local myapp.test   # Generate certificate for custom domain
```

This is an optional feature for developers who need to test HTTPS locally. It:
- Requires the CA bundle to be installed first (`pvm cert bundle`)
- Creates a self-signed certificate valid for 825 days
- Generates both `.crt.pem` and `.key.pem` files under `storage/data/php/cert/local`
- Includes the certificate in a separate PHP trust bundle
- Allows you to configure your local web server to use these files

**Important Notes:**
- These certificates are for local development only — do not use them in production
- The private key must not be shared
- The certificate is trusted by PHP clients using this PHP configuration, but not automatically by Windows or browsers
- Most users only need `pvm cert bundle` — `pvm cert local` is only for specific local HTTPS testing scenarios

PVM leaves `openssl.capath` unchanged: OpenSSL expects that setting to point to a directory of individually hashed certificates, not to a PEM bundle file.

### Repair PVM Environment

Repair the PVM environment by recreating missing directories, templates, and configuration files, and fixing the .env file:

```sh
pvm repair
```

This command is safe to run multiple times — existing files and directories are left untouched. It's useful after a partial installation or when files are accidentally deleted.

### Check logs

```sh
pvm log # Default value for pagination is 5

pvm log --pageSize=<number>
# Example: pvm log --pageSize=3

pvm log  --search=<term>
# Example: pvm log --search=error

pvm log --clear [--yes|-y]
# Clears the log file (prompts for confirmation unless -y or --yes is used)
# Example: pvm log --clear -y # Skip confirmation
```

### Manage PHP Configuration Profiles

Save, load, and share PHP settings and extensions using JSON profiles:

```sh
# Save current PHP configuration to a profile
pvm profile save <name> [description]
# Example: pvm profile save development
# Example: pvm profile save production "Production configuration"

# Load and apply a saved profile
pvm profile load <name>
# Example: pvm profile load development

# List all available profiles
pvm profile list

# Show detailed profile contents
pvm profile show <name>
# Example: pvm profile show development

# Delete a profile
pvm profile delete <name> [--yes|-y]
# Example: pvm profile delete old-profile
# Example: pvm profile delete old-profile -y # Skip confirmation

# Remove all profiles files
pvm profile clear [--yes|-y]
# Example: pvm profile clear -y # Skip confirmation

# Export profile to a JSON file
pvm profile export <name> [path]
# Example: pvm profile export development
# Example: pvm profile export dev ./backup.json

# Import profile from a JSON file
pvm profile import <path> [name]
# Example: pvm profile import ./my-profile.json
# Example: pvm profile import ./profile.json custom-name
```

**Profile Structure**: Profiles are stored as JSON files in `storage/data/profiles/` and contain:

- Popular/common PHP settings (key-value pairs with enabled/disabled state)
- Popular/common extensions (enabled/disabled state and type)
- Metadata (name, description, creation date, PHP version)

**Note**: Only popular/common settings and extensions are saved in profiles. This keeps profiles focused and manageable.

### Managing Cache

Manage the cache directory and its contents:

```sh
# List files in the cache directory
pvm cache list

# Show details of a specific cache file
pvm cache show <name>
# Example: pvm cache show example-cache

# Remove a specific cache file
pvm cache delete <name> [--yes|-y]
# Example: pvm cache delete example-cache
# Example: pvm cache delete example-cache -y # Skip confirmation

# Remove all cache files
pvm cache clear [--yes|-y]
# Example: pvm cache clear -y # Skip confirmation
```

### Performance & User Experience

Long-running operations — listing available PHP versions, fetching extensions, running multi-config test scripts — execute as background jobs with a spinner shown in the terminal, so the CLI stays responsive.

### Sound Notifications

PVM can play optional notification sounds when long-running commands complete or fail.

Configure the feature in `.env`:

```env
# Enable sound notifications
SOUNDS_DISABLED=false

# Disable sound notifications (default)
SOUNDS_DISABLED=true
```

**Sound Feedback Features:**

- Success sounds play after successful command completion
- Error sounds play when commands fail
- Test completion sounds play after running tests
- User prompt sounds play during confirmation prompts
- Sounds are automatically disabled in subprocess mode

### Command Aliases

You can use the following aliases for commonly used commands.

To view the complete list from the CLI:

```sh
pvm aliases
```

**Usage Examples:**

```sh
# Using aliases instead of full commands
pvm i 8.4               # Same as: pvm install 8.4
pvm ls                  # Same as: pvm list
pvm switch 8.4          # Same as: pvm use 8.4
pvm cur                 # Same as: pvm current
pvm u 8.4               # Same as: pvm uninstall 8.4
pvm ? setup             # Same as: pvm help setup
pvm fix                 # Same as: pvm repair
pvm upgrade             # Same as: pvm update
```

| Alias  | Command   |
| ------ | --------- |
| ?      | help      |
| h      | help      |
| ver    | version   |
| init   | setup     |
| cur    | current   |
| active | current   |
| ls     | list      |
| i      | install   |
| u      | uninstall |
| switch | use       |
| on     | enable    |
| off    | disable   |
| a      | add       |
| +      | add       |
| rm     | remove    |
| -      | remove    |
| del    | delete    |
| cls    | clear     |
| logs   | log       |
| upgrade| update    |
| fix    | repair    |

**Customizing Aliases:**

You can customize aliases by editing the `storage/data/templates/aliases.json` file.

### Build Types

| Option | Meaning         |
| ------ | --------------- |
| x86    | 32-bit          |
| x64    | 64-bit          |
| ts     | Thread Safe     |
| nts    | Non Thread Safe |

### Namespaced Commands

The following command groups support both syntaxes:

```sh
pvm help <subcommand>
pvm help:<subcommand>

pvm ini <subcommand>
pvm ini:<subcommand>

pvm profile <subcommand>
pvm profile:<subcommand>

pvm cache <subcommand>
pvm cache:<subcommand>
```

## Data Storage

| Item         | Location                             |
| ------------ | ------------------------------------ |
| PHP Versions | storage/data/php/versions            |
| Certificates | storage/data/php/cert                |
| Templates    | storage/data/templates               |
| Profiles     | storage/data/profiles/               |
| Cache        | storage/data/cache/                  |
| State        | storage/data/state/                  |
| Logs         | storage/logs/                        |
| Assets       | assets/                              |

**Note:** The `storage/data/templates/` directory contains `aliases.json` and `scripts.json` for customizing command aliases and test scripts. The `storage/data/state/` directory stores runtime state information.

## Project Structure

- `src/pvm.ps1` is the PowerShell entry point; `pvm.bat` selects the available PowerShell engine.
- `src/core/router.ps1` defines command help and command metadata, including setup requirements and namespaced-command support.
- `src/core/bootstrap.ps1` normalizes input, validates commands, dispatches actions, and handles command-level errors.
- `src/core/handlers.ps1` connects top-level commands to the operations in `src/actions/`.
- `src/helpers/args.ps1` resolves CLI tokens and reports conflicting architecture/build-type selections.
- `src/helpers/config.ps1` assembles application and environment configuration; 
- `src/actions/` contains feature operations and their specialized helpers.
- `src/imports.ps1` loads helpers, core scripts, then actions, sorting scripts within each group for deterministic startup.

## Running Tests

Run tests against the PowerShell scripts in the repo — especially useful for contributors verifying changes before submitting a pull request:

### Requirements

To run the test suite, install the Pester testing framework.

Open PowerShell as Administrator and run:

```powershell
Install-Module -Name Pester -Force -SkipPublisherCheck
```

> 💡 If prompted to trust the repository, type Y and press Enter.

You can verify the installation with:

```powershell
Get-Module -ListAvailable Pester
```

### Run the tests

By default, pvm test auto-detects pwsh if available, falling back to powershell. Use --shell=powershell or --shell=pwsh to force a specific engine — useful for verifying PS 5.1/7 cross-version compatibility.

```sh
pvm test <files> [--exclude=<files>] [--coverage[=<number>]] [--verbosity=<verbosity>] [--tag=<tag>] [--sort=<sort>] [--group=<group>] [--shell=<shell>] [--pester=<version>] [--mute]

# Examples:
pvm test # .............................. Runs all tests with Normal (default) verbosity.
pvm test use install # .................. Runs only 'use.tests.ps1' and 'install.tests.ps1' files with Normal verbosity.
pvm test --exclude=use,install # ........ Runs all tests except 'use.tests.ps1' and 'install.tests.ps1' with Normal verbosity.
pvm test --verbosity=Detailed # ......... Runs all tests with Detailed verbosity.
pvm test --coverage # ................... Runs all tests and generates coverage report (target: 75%)
pvm test --coverage=80.5 # .............. Runs all tests and generates coverage report (target: 80.5%)
pvm test --sort=duration # .............. Runs all tests and sorts results by duration (ascending)
pvm test --sort=-duration # ............. Runs all tests and sorts results by duration (descending)
pvm test --sort=file # .................. Runs all tests and sorts results by file name.
pvm test --tag=myTag #................... Runs only runs tests with tag "myTag".
pvm test --group=folder # ............... Runs all tests and groups results by folder.
pvm test --group=coverage # ............. Runs all tests and groups results by coverage band.
pvm test --shell=powershell # ........... Forces Windows PowerShell (powershell.exe) instead of auto-detected pwsh.
pvm test --shell=pwsh # ................. Forces PowerShell 7+ (pwsh.exe).
pvm test --pester=5.7.0 # ............... Forces Pester 5.7.0.
pvm test --mute #........................ Runs tests with sound notifications disabled (SOUNDS_DISABLED = true)
```

### Test Scripts

PVM includes reusable scripts, similar to Composer or npm scripts, allowing frequently used test commands to be executed with a short alias.

The test runner provides visual feedback with spinner animations during execution and sound notifications upon completion (see [Sound Notifications](#sound-notifications) for configuration).

```sh
# Run a specific script
pvm run <script-name> [files...] [--mute]

# List all available predefined scripts
pvm run --list

# Examples:
pvm run test:quiet # ................ Runs tests with verbosity set to None
pvm run test:cov80 # ................ Runs tests with 80% coverage target
pvm run test:cov90 # ................ Runs tests with 90% coverage target
pvm run test:duration # ............. Runs tests with duration descending sort
pvm run test:verbose # .............. Runs tests with coverage and detailed output
pvm run test:shell # ................ Runs tests with Windows PowerShell and PowerShell Core
pvm run test:pester # ............... Runs tests with Pester 5.7.1 and 6.0.0
pvm run test:matrix # ............... Runs tests with all supported PowerShell versions and Pester versions
pvm run test:matrix --mute # ........ Runs tests with sound notifications disabled (SOUNDS_DISABLED = true)
pvm run test:matrix use install # ... Runs only 'use.tests.ps1' and 'install.tests.ps1' with all supported PowerShell versions and Pester versions
```

**Available Scripts:**

| Script Name | Command | Description |
|-------------|---------|-------------|
| `test:quiet` | `pvm test --coverage=85 --sort=coverage --group=folder --verbosity=None` | Runs tests with verbosity set to None |
| `test:cov80` | `pvm test --coverage=80 --sort=coverage --group=folder --verbosity=None` | Runs tests with 80% coverage target |
| `test:cov90` | `pvm test --coverage=90 --sort=coverage --group=folder --verbosity=None` | Runs tests with 90% coverage target |
| `test:duration` | `pvm test --sort=-duration --group=folder --verbosity=None` | Runs tests with duration descending sort |
| `test:verbose` | `pvm test --coverage=85 --sort=coverage --group=folder --verbosity=Detailed` | Runs tests with coverage and detailed output |
| `test:shell` | `pvm test --coverage=85 --verbosity=None --sort=coverage --group=folder --shell=powershell` and `--shell=pwsh` | Runs tests with both pwsh and powershell |
| `test:pester` | `pvm test --coverage=85 --verbosity=None --sort=coverage --group=folder --pester=5.7.1` and `--pester=6.0.0` | Runs tests with Pester 5.7 and 6.0 |
| `test:matrix` | `pvm test --coverage=85 --verbosity=None --sort=coverage --group=folder --shell=powershell --pester=5.7.1`, `pvm test --coverage=85 --verbosity=None --sort=coverage --group=folder --shell=pwsh --pester=5.7.1`, and `pvm test --coverage=85 --verbosity=None --sort=coverage --group=folder --shell=pwsh --pester=6.0.0` | Runs the predefined shell/Pester matrix combinations |

**Customizing Scripts:**

You can customize scripts by editing the `storage/data/templates/scripts.json` file, Add or modify scripts to suit your workflow.

## Contributing

Please see [CONTRIBUTING](CONTRIBUTING.md) for details.

## Credits

- [Driss](https://github.com/drissboumlik)
- [All Contributors](https://github.com/usepvm/pvm/graphs/contributors?all=1)

## License

The MIT License (MIT). Please see [License File](LICENSE) for more information.
