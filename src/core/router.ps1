
function Get-HelpAction {
    return @{
        command     = 'pvm help <command>';
        description = 'Display help, add <command> to get specific help for a command.';
        usage       = [ordered]@{
            USAGE       = 'pvm help|-h|--help <command>';
            DESCRIPTION = @(
                'Displays help for a command.',
                'If no command is provided, displays help for all commands.'
            );
        };
        action      = {
            param ($arguments)
            return Invoke-Help -arguments $arguments
        }
    }
}

function Get-VersionAction {
    return @{
        command     = 'pvm version';
        description = 'Display the current PVM version.';
        usage       = [ordered]@{
            USAGE       = 'pvm version|-v|--version'
            DESCRIPTION = @('Displays the current PVM version.')
        }
        action      = { return Invoke-Version }
    }
}

function Get-SetupAction {
    return @{
        command     = 'pvm setup';
        description = 'Set up the PVM environment and PHP paths.';
        usage       = [ordered]@{
            USAGE       = 'pvm setup';
            DESCRIPTION = @(
                'Sets environment variables and config paths for PHP.',
                'This command should be run once after installation to configure PVM for first use.'
            )
        };
        action      = { return Invoke-Setup }
    }
}

function Get-CurrentAction {
    return @{
        command     = 'pvm current';
        description = 'Display the active PHP version.';
        usage       = [ordered]@{
            USAGE       = 'pvm current'
            DESCRIPTION = @(
                'Shows the currently active PHP version, including the absolute path.',
                'It also shows the status of xdebug and opcache.'
            )
        };
        action      = { return Invoke-Current }
    }
}

function Get-ListAction {
    return @{
        command     = 'pvm list [options]';
        description = "List installed PHP versions, or use 'available' to show versions that can be installed.";
        usage       = [ordered]@{
            USAGE       = 'pvm list [available] [--search=<term>] [--source=<releases|archives>] [--update] [x86|x64] [ts|nts] (alias: ls for list)'
            DESCRIPTION = @(
                'Shows installed PHP versions.'
                "With the 'available' argument, shows PHP versions available for installation. The available-version list is cached for $($Global:PVMConfig.env.CACHE_MAX_HOURS) hours."
                "With 'available', '--source=releases' or '--source=archives' shows only versions from that source."
                'With the --update flag, updates the installed PHP versions cache.'
            )
            OPTIONS     = @(
                '--update ........................... Update the installed PHP versions cache'
                '--source=<releases|archives> ....... Show only releases or archives (requires available)'
            )
            EXAMPLES    = @(
                'pvm list ............................... Show installed versions'
                'pvm list x64 ts ........................ Show installed versions matching x64 TS'
                'pvm list available ..................... Show versions available for installation instead of installed versions'
                'pvm list available x64 ts .............. Show versions available matching x64 TS'
                'pvm list available --source=releases ... Show only release versions available for installation'
                'pvm list available --source=archives ... Show only archived versions available for installation'
                'pvm list --search=8.2 .................. Show installed versions with 8.2 in the name'
                'pvm list available --search=8.2 ........ Show available versions with 8.2 in the name'
                'pvm list --update ...................... Update the installed PHP versions cache'
            )
        };
        action      = {
            param ($arguments)
            return Invoke-List -arguments $arguments
        }
    }
}

function Get-InstallAction {
    return @{
        command     = 'pvm install <version> [options]';
        description = "Install a specific PHP version (or multiple versions), 'latest', or use 'auto' to install the version from composer.json or .php-version.";
        usage       = [ordered]@{
            USAGE       = 'pvm install <version> [version...] [x86|x64] [ts|nts] (alias: pvm i <version>) | pvm install auto|latest [x86|x64] [ts|nts]'
            DESCRIPTION = @(
                'Downloads and installs the PHP version(s).'
                "Use 'auto' to automatically select the version based on project configuration files."
                "Use 'latest' to install latest PHP version."
                'Multiple versions can be specified to install them in sequence.'
            )
            ARGUMENTS   = @(
                '<version> .................... The version must be a number e.g. 8, 8.2 or 8.2.0 (required)'
                '[version] .................... Additional versions to install (optional)'
                'auto ......................... Auto-detect version from project files'
                'latest ....................... Install the latest available PHP version'
            )
            EXAMPLES    = @(
                'pvm install 8.2 .............. Install specific version'
                'pvm install 8.2 8.3........... Install multiple versions'
                'pvm install auto ............. Install detected version from project files (.php-version or composer.json)'
                'pvm install 8.2 x64 ts ....... Install specific version matching x64 TS'
                'pvm install latest ........... Install the latest available PHP version'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Install -arguments $arguments
        }
    }
}

function Get-UseAction {
    return @{
        command     = 'pvm use <version>|[auto]';
        description = "Switch to a specific PHP version, or use 'auto' to select the version from composer.json or .php-version.";
        usage       = [ordered]@{
            USAGE       = 'pvm use <version> | pvm use auto'
            DESCRIPTION = @(
                "Switches the active PHP version. You can specify a version number or use 'auto'"
                'to automatically select the version based on project configuration files.'
            )
            ARGUMENTS   = @(
                '<version> ............ Specific PHP version to use'
                'auto ................. Auto-detect version from project files'
            )
            EXAMPLES    = @(
                'pvm use 8.2.0 ........ Switches to PHP version 8.2.0'
                'pvm use auto ......... Automatically uses version from composer.json or .php-version file'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Use -arguments $arguments
        }
    }
}

function Get-UninstallAction {
    return @{
        command     = 'pvm uninstall <version>';
        description = 'Remove an installed PHP version (or multiple versions).';
        usage       = [ordered]@{
            USAGE       = 'pvm uninstall <version> [version...] (alias: pvm u <version>)'
            DESCRIPTION = @(
                'Removes the specified PHP version(s) from your system.'
                'The version must be a version number that is currently installed.'
                'Multiple versions can be specified to uninstall them in sequence.'
            )
            ARGUMENTS   = @(
                '<version> ..................... The version must be a number e.g. 8, 8.2 or 8.2.0 (required)'
                '[version] ..................... Additional versions to uninstall (optional)'
            )
            OPTIONS     = @(
                '--yes|-y ...................... Skip confirmation prompt for all versions'
            )
            EXAMPLES    = @(
                'pvm uninstall 8.2.0 ........... Uninstall single version'
                'pvm uninstall 8.2.0 8.3.0 ..... Uninstall multiple versions'
                'pvm uninstall 8.2.0 -y ........ Uninstall without confirmation'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Uninstall -arguments $arguments
        }
    }
}

function Get-IniAction {
    return @{
        command     = 'pvm ini <action> <args>';
        description = 'Manage php.ini settings and extensions for the active PHP version.';
        usage       = [ordered]@{
            USAGE       = 'pvm ini <action> <args>'
            DESCRIPTION = @(
                'Manage PHP configuration (php.ini) settings and extensions for the currently active PHP version.'
            )
            ARGUMENTS   = @(
                'set <setting>=<value> [--disable] ........................... Set a php.ini configuration value'
                'get <setting> ............................................... Get a php.ini configuration value'
                'enable <extension> .......................................... Enable a PHP extension'
                'disable <extension> ......................................... Disable a PHP extension'
                'status <extension> .......................................... Check if extension is enabled'
                'info [extensions] [settings] [--search=<term>] .............. Displays information about the environment and php.ini information summary'
                'backup [--clear] ............................................ Create a backup of php.ini (use --clear to remove old backups)'
                'restore ..................................................... Restore original php.ini from backup'
                'add <extension> [--yes|-y] .................................. Install a PHP extension (handles duplicate extension names)'
                'remove <extension> [--yes|-y] ............................... Remove a PHP extension'
                "ext [available] [--search=<term>]|[info <extension>] ........ Lists the PHP extensions. Type 'available' at the end to see what can be installed."
            )
            EXAMPLES    = @(
                'pvm ini set memory_limit=256M ............................... Sets memory limit to 256MB and enables the setting'
                'pvm ini set opcache.enable=1 --disable ...................... Sets opcache.enable to 1 and disables the setting'
                "pvm ini set memory=1G ....................................... Shows matching settings for 'memory' then prompts for value and enables the setting"
                "pvm ini set memory .......................................... Shows matching settings for 'memory' then prompts for value and enables the setting"
                'pvm ini get memory_limit .................................... Shows current memory limit setting'
                "pvm ini get memory...... .................................... Shows matching settings for 'memory' setting"
                'pvm ini enable mysqli ....................................... Enables the mysqli extension'
                "pvm ini enable sql .......................................... Shows matching extensions for 'sql' then enables the chosen one"
                'pvm ini disable xdebug ...................................... Disables the xdebug extension'
                "pvm ini disable sql ......................................... Shows matching extensions for 'sql' then disables the chosen one"
                'pvm ini status opcache ...................................... Shows opcache extension status'
                "pvm ini status sql .......................................... Shows matching extensions status for 'sql'"
                'pvm ini info ................................................ Lists php.ini settings and extensions'
                "pvm ini info --search=cache ................................. Lists php.ini settings and extensions with 'cache' in their name"
                'pvm ini info extensions ..................................... Lists php.ini extensions only'
                'pvm ini info settings ....................................... Lists php.ini settings only'
                'pvm ini backup .............................................. Creates a backup of php.ini'
                "pvm ini backup --clear ...................................... Cleans up old backups (keeps last $($Global:PVMConfig.env.INI_BACKUP_KEEP_COUNT), removes backups older than $($Global:PVMConfig.env.INI_BACKUP_MAX_DAYS) days)"
                'pvm ini restore ............................................. Restores php.ini from backup (prompts to select which backup)'
                'pvm ini add opcache ......................................... Installs the opcache extension'
                "pvm ini add sql ............................................. Shows matching extensions for 'sql' then installs the chosen one"
                'pvm ini remove xdebug ....................................... Removes the xdebug extension'
                "pvm ini remove sql .......................................... Shows matching extensions for 'sql' then removes the chosen one"
                'pvm ini ext ................................................. Lists the PHP extensions'
                'pvm ini ext available ....................................... Lists available PHP extensions'
                "pvm ini ext --search=zip .................................... Lists PHP extensions with 'zip' in their name"
                "pvm ini ext available --search=zip .......................... Lists available PHP extensions with 'zip' in their name"
                "pvm ini ext info zip ........................................ Lists PHP extensions with 'zip' in their name and their information"
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Ini -arguments $arguments
        }
    }
}

function Get-ProfileAction {
    return @{
        command     = 'pvm profile <action> <args>';
        description = 'Save, load, inspect, import, and export PHP configuration profiles.';
        usage       = [ordered]@{
            USAGE       = 'pvm profile <action> [args]'
            DESCRIPTION = @(
                'Manage PHP configuration profiles stored as JSON files.',
                'Profiles contain popular/common PHP settings and extension states that can be saved and loaded.',
                "Only popular/common settings and extensions are included. Other settings/extensions can be added manually using 'pvm ini' commands."
            )
            ARGUMENTS   = @(
                'save <name> [description] .................... Save current PHP configuration to a profile'
                'load <name> .................................. Load and apply a saved profile'
                'list ......................................... List all available profiles'
                'show <name> .................................. Show detailed profile contents'
                'delete <name> [--yes|-y] ..................... Delete a profile'
                'clear [--yes|-y] ............................. Delete all profiles files'
                'export <name> [path] .......................... Export profile to a JSON file (default path: current directory)'
                'import <path> [name] .......................... Import a profile (default name: name in profile)'
            )
            EXAMPLES    = @(
                "pvm profile save development ................. Saves current config as 'development' profile"
                "pvm profile save production 'Prod config' .... Saves with description"
                "pvm profile load development ................. Applies 'development' profile to current PHP"
                'pvm profile list ............................. Lists all saved profiles'
                'pvm profile show development ................. Shows detailed profile information'
                'pvm profile delete old-profile ............... Deletes a profile'
                'pvm profile clear ............................ Deletes all profiles files'
                'pvm profile export development ............... Exports profile to current directory'
                'pvm profile export dev ./backup.json ......... Exports to specific path'
                'pvm profile import ./my-profile.json ......... Imports profile from file'
                'pvm profile import ./profile.json custom ..... Imports with custom name'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Profile -arguments $arguments
        }
    }
}

function Get-CertAction {
    return @{
        command     = 'pvm cert <bundle|local> [hostname]';
        description = 'Manage PHP CA bundles (required for HTTPS) and local development certificates.';
        usage       = [ordered]@{
            USAGE       = 'pvm cert <bundle|local> [hostname]'
            DESCRIPTION = @(
                'Certificate management is split into two distinct features:',
                '',
                '1. CA Bundle (REQUIRED for HTTPS):',
                '   PHP requires a trusted CA bundle to verify TLS certificates for HTTPS requests.',
                '   Without this, Composer, API calls, and package downloads may fail with SSL errors.',
                "   Run 'pvm cert bundle' once after installing PHP to enable HTTPS support.",
                '',
                '2. Local Certificates (OPTIONAL for local development):',
                '   Generate self-signed certificates for local development (localhost, custom domains).',
                '   Useful when testing HTTPS locally or developing applications that require SSL.',
                '   These certificates are NOT for production use.'
            )
            ARGUMENTS   = @(
                'bundle .................................. Download and configure trusted CA bundle (RECOMMENDED)'
                'local [hostname] ...................... Generate self-signed certificate for local development (OPTIONAL)'
            )
            EXAMPLES    = @(
                'pvm cert bundle ...................... Download CA bundle and configure active PHP (run once)'
                'pvm cert local ....................... Generate a localhost certificate and trust it in PHP'
                'pvm cert local myapp.test ............ Generate and trust a certificate for myapp.test'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Cert -arguments $arguments
        }
    }
}

function Get-InfoAction {
    return @{
        command     = 'pvm info [--verbose]';
        description = 'Show PVM status and environment information.';
        usage       = [ordered]@{
            USAGE       = 'pvm info | pvm info --verbose'
            DESCRIPTION = @(
                'Displays information about the environment,'
                'including PVM version, currently active PHP version, paths, and environment variables.'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Info -arguments $arguments
        }
    }
}

function Get-AliasesAction {
    return @{
        command     = 'pvm aliases';
        description = 'List all command aliases.';
        usage       = [ordered]@{
            USAGE       = 'pvm aliases'
            DESCRIPTION = @(
                'Lists all available aliases.'
            )
        }
        action      = { return Invoke-Aliases }
    }
}

function Get-LogAction {
    return @{
        command     = 'pvm log <options>';
        description = 'Display recent PVM log entries.';
        usage       = [ordered]@{
            USAGE       = "pvm log [--pageSize=<number>] [--search=<term>] [--clear] (default is $($Global:PVMConfig.env.DEFAULT_LOG_PAGE_SIZE))"
            DESCRIPTION = @(
                'Displays the PVM log file contents, showing recent errors,'
                'and system messages. Useful for troubleshooting issues.'
            )
            OPTIONS     = @(
                '--clear ....................... Clear the log file (prompts for confirmation)'
            )
            EXAMPLES    = @(
                "pvm log ....................... Shows the last $($Global:PVMConfig.env.DEFAULT_LOG_PAGE_SIZE) entries of the log file"
                'pvm log --pageSize=50 ......... Shows the last 50 entries of the log file'
                "pvm log --search=error ........ Shows entries matching 'error' term"
                'pvm log --clear ............... Clears the log file'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Log -arguments $arguments
        }
    }
}

function Get-RepairAction {
    return @{
        command     = 'pvm repair';
        description = 'Repair the PVM environment and fix the .env file.';
        usage       = [ordered]@{
            USAGE       = 'pvm repair'
            DESCRIPTION = @(
                'Ensures all required PVM directories and default files exist.',
                'Safe to run multiple times — existing files and directories are left untouched.',
                'Useful after a partial installation or when files are accidentally deleted.'
                'Also checks and fixes the .env file to ensure it is valid and contains all required variables.'
            )
        }
        action      = { return Invoke-Repair }
    }
}

function Get-CacheAction {
    return @{
        command     = 'pvm cache <action> <args>';
        description = 'List, inspect, delete, or clear PVM cache files.';
        usage       = [ordered]@{
            USAGE       = 'pvm cache <action> <args>'
            DESCRIPTION = @(
                'Manage PVM cache files stored in the cache directory.'
            )
            ARGUMENTS   = @(
                'list ......................................... List all available cache files'
                'show <name> .................................. Show detailed cache file contents'
                'delete <name> [--yes|-y] ..................... Delete a cache file'
                'clear [--yes|-y] ............................. Delete all cache files'
            )
            EXAMPLES    = @(
                'pvm cache list ............................... Lists all available cache files'
                'pvm cache show available_php_versions ........ Shows detailed cache file information'
                'pvm cache delete old-cache ................... Deletes a cache file'
                'pvm cache clear .............................. Deletes all cache files'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Cache -arguments $arguments
        }
    }
}

function Get-UpdateAction {
    return @{
        command     = 'pvm update [--check]';
        description = 'Update PVM to the latest version from git repository.';
        usage       = [ordered]@{
            USAGE       = 'pvm update [--check]'
            DESCRIPTION = @(
                'Updates PVM by pulling the latest changes from the git repository.',
                'Requires Git to be installed and PVM to be installed from a git clone.',
                'Checks for uncommitted changes before updating.'
            )
            OPTIONS     = @(
                '--check .................... Only check for updates without applying them'
            )
            EXAMPLES    = @(
                'pvm update ................. Updates PVM to the latest version'
                'pvm update --check ......... Checks for updates without applying them'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Update -arguments $arguments
        }
    }
}

function Get-TestAction {
    return @{
        command     = 'pvm test <options>';
        description = 'Run the PVM test suite.';
        usage       = [ordered]@{
            USAGE       = 'pvm test <files> [--exclude=<files>] [--coverage[=<number>]] [--verbosity=<verbosity>] [--tag=<tag>] [--sort=<sort>] [--group=<group>] [--shell=<shell>] [--pester=<version>] [--mute]'
            DESCRIPTION = @(
                'Runs the PVM test suite to verify that the installation and configuration'
                'are working correctly. This includes testing PHP version switching,'
                'path resolution, and core functionality.'
            )
            ARGUMENTS   = @(
                'files ................................. Run only specific test files (e.g. use, install)'
            )
            OPTIONS     = @(
                '--sort=[coverage|duration|file] ....... Sort tests results by coverage, duration or file names, add - to reverse sort'
                '--group=[folder|coverage] ............. Group test results by folder or coverage bands'
                "--coverage[=<number>] ................. Generate coverage report with optional target percentage (default: $($Global:PVMConfig.test.coverage.default)%)"
                '--verbosity=<verbosity> ............... Set verbosity level (None, Normal, Detailed, Diagnostic)'
                '--tag=<tag> ........................... Run only tests with specific tag'
                '--exclude=[files] ..................... Run all tests except selected files'
                '--shell=<shell> ....................... Run tests with a specific shell (powershell, pwsh)'
                '--pester=<version> .................... Run tests with a specific Pester version'
                '--mute ................................ Disable sound notifications (SOUNDS_DISABLED = true)'
            )
            EXAMPLES    = @(
                "pvm test .............................. Runs all tests with $($Global:PVMConfig.test.verbosity.default) (default) verbosity"
                "pvm test use install .................. Runs only use.tests.ps1 and install.tests.ps1 with $($Global:PVMConfig.test.verbosity.default) verbosity."
                "pvm test --exclude=use,install ........ Runs all tests except use.tests.ps1 and install.tests.ps1 with $($Global:PVMConfig.test.verbosity.default) verbosity."
                'pvm test --verbosity=Detailed ......... Runs all tests with Detailed verbosity.'
                "pvm test --coverage ................... Runs all tests and generates coverage report (target: $($Global:PVMConfig.test.coverage.default)%)"
                'pvm test --coverage=80 ................ Runs all tests and generates coverage report (target: 80%)'
                "pvm test --tag=unit ................... Runs only tests with tag 'unit'"
                'pvm test --sort=coverage .............. Runs all tests and sort results by coverage'
                'pvm test --sort=-coverage ............. Runs all tests and sort results by coverage (descending)'
                'pvm test --group=coverage ............. Runs all tests and group results by coverage bands'
                'pvm test --group=folder ............... Runs all tests and group results by folder'
                'pvm test --shell=powershell ........... Runs all tests with Windows PowerShell (powershell.exe)'
                'pvm test --pester=5.7.0 ............... Runs all tests with Pester 5.7.0'
                'pvm test --mute ....................... Runs tests with sound notifications disabled (SOUNDS_DISABLED = true)'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Test -arguments $arguments
        }
    }
}

function Get-RunAction {
    return @{
        command     = 'pvm run <script-name>|[options]';
        description = 'Run a predefined script from the scripts configuration.';
        usage       = [ordered]@{
            USAGE       = 'pvm run <script-name> [files...] [--mute] | pvm run --list'
            DESCRIPTION = @(
                'Runs a predefined script from the scripts configuration.',
                'Scripts are shortcuts for common commands with predefined options.'
            )
            EXAMPLES    = @(
                'pvm run --list ............................. Lists all available scripts'
                'pvm run test:quiet ......................... Runs tests with verbosity set to None'
                'pvm run test:cov80 ......................... Runs tests with 80% coverage target'
                'pvm run test:cov90 ......................... Runs tests with 90% coverage target'
                'pvm run test:duration ...................... Runs tests with duration descending sort'
                'pvm run test:verbose ....................... Runs tests with coverage and detailed output'
                'pvm run test:shell ......................... Runs tests with Windows PowerShell and PowerShell Core'
                'pvm run test:pester ........................ Runs tests with Pester 5.7.1 and 6.0.0'
                'pvm run test:matrix ........................ Runs tests with all supported PowerShell versions and Pester versions'
                'pvm run test:matrix --mute ................. Runs tests with sound notifications disabled (SOUNDS_DISABLED = true)'
                'pvm run test:matrix use install ............ Runs tests for use and install with all supported PowerShell versions and Pester versions'
            )
        }
        action      = {
            param ($arguments)
            return Invoke-Run -arguments $arguments
        }
    }
}

function Get-Actions {
    return [ordered]@{
        'help' = @{
            order = 0; itemOrder = 0; group = 'Getting Started';
            supportsNamespace = $true; requiresSetup = $false;
            data = (Get-HelpAction)
        }
        'version' = @{
            order = 0; itemOrder = 1; group = 'Getting Started';
            data = (Get-VersionAction)
        }
        'setup' = @{
            order = 0; itemOrder = 2; group = 'Getting Started';
            requiresSetup = $false;
            data = (Get-SetupAction)
        }
        'current' = @{
            order = 1; itemOrder = 0; group = 'PHP Version Management';
            data = (Get-CurrentAction)
        }
        'list' = @{
            order = 1; itemOrder = 1; group = 'PHP Version Management';
            data = (Get-ListAction)
        }
        'install' = @{
            order = 1; itemOrder = 2; group = 'PHP Version Management';
            data = (Get-InstallAction)
        }
        'use' = @{
            order = 1; itemOrder = 3; group = 'PHP Version Management';
            data = (Get-UseAction)
        }
        'uninstall' = @{
            order = 1; itemOrder = 4; group = 'PHP Version Management';
            data = (Get-UninstallAction)
        }
        'info' = @{
            order = 3; itemOrder = 0; group = 'Info and Diagnostics';
            data = (Get-InfoAction)
        }
        'ini' = @{
            order = 2; itemOrder = 0; group = 'PHP Configuration';
            supportsNamespace = $true;
            data = (Get-IniAction)
        }
        'cert' = @{
            order = 2; itemOrder = 2; group = 'PHP Configuration';
            data = (Get-CertAction)
        }
        'profile' = @{
            order = 2; itemOrder = 1; group = 'PHP Configuration';
            supportsNamespace = $true;
            data = (Get-ProfileAction)
        }
        'cache' = @{
            order = 4; itemOrder = 1; group = 'Maintenance';
            supportsNamespace = $true;
            data = (Get-CacheAction)
        }
        'aliases' = @{
            order = 3; itemOrder = 1; group = 'Info and Diagnostics';
            data = (Get-AliasesAction)
        }
        'repair' = @{
            order = 4; itemOrder = 0; group = 'Maintenance';
            requiresSetup = $false;
            data = (Get-RepairAction)
        }
        'test' = @{
            order = 5; itemOrder = 0; group = 'Development';
            data = (Get-TestAction)
        }
        'update' = @{
            order = 4; itemOrder = 2; group = 'Maintenance';
            requiresSetup = $false;
            data = (Get-UpdateAction)
        }
        'run' = @{
            order = 5; itemOrder = 1; group = 'Development';
            data = (Get-RunAction)
        }
        'log' = @{
            order = 3; itemOrder = 2; group = 'Info and Diagnostics';
            requiresSetup = $false;
            data = (Get-LogAction)
        }
    }
}
