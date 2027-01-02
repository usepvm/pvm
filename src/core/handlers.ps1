
function Invoke-Help {
    param ($arguments)

    $command = $arguments[0]
    if ($command) {
        $actions = Get-Actions
        $usage = $actions[$command].data.usage
        if ($null -eq $usage) {
            Show-LabelledWarning -message "`nNo usage information available for the '$command' command."
            return -1
        }
        foreach ($key in $usage.Keys) {
            Show-Info -message "`n$key`:"
            if ($usage[$key] -is [array]) {
                $($usage.$key) | ForEach-Object -Process { Show-Message -message "  $_" }
            } else {
                Show-Message -message "  $($usage[$key])"
            }
        }
    } else {
        Show-Usage -arguments $arguments
    }

    return 0
}

function Invoke-Version {
    Show-PVMVersion
    return 0
}

function Invoke-Setup {
    if (Test-PVMNotSetup) {
        $null = Initialize-EnvironmentDirectoriesAndFiles
        $envCode = New-EnvFile -overwrite $true

        if ($envCode -eq 0) { Wait-ForEnvEdit }

        $code = Initialize-PVM
    } else {
        Show-LabelledInfo -message 'PVM is already setup' -noNewLine
        $code = 0
    }
    $optimized = Optimize-SystemPath
    if ($optimized -ne 0) {
        Show-LabelledWarning -message 'Failed to optimize system path.'
    }

    return $code
}

function Invoke-Current {
    $result = Get-CurrentPHPVersion
    if (-not $result.version) {
        Show-LabelledWarning -message "No PHP version is currently set. Please use 'pvm use <version>' to set a version."
        return -1
    }
    $text = "`nRunning version: PHP $($result.version)"
    if ($result.buildType) {
        $text += " $($result.buildType)"
    }
    if ($result.arch) {
        $text += " $($result.arch)"
    }
    Show-Message -message $text

    $status = Get-PHPStatus -phpPath $result.path -version $result.version

    if (-not $status -or $status.Length -eq 0) {
        Show-LabelledWarning -message 'No status information available for the current PHP version.'
        return -1
    }

    # Display zend extensions
    $maxNameLength = ($status.name | Measure-Object -Maximum Length).Maximum + ($Global:PVMConfig.env.MIN_PAD_RIGHT_LENGTH * 2)
    foreach ($ext in $status) {
        $statusText = if ($ext.text) { $ext.text } else { $ext.status }

        if ($ext.version) {
            $textInfo = "  $($ext.name) v$($ext.version) ".PadRight($maxNameLength, '.')
        } else {
            $textInfo = "  $($ext.name) ".PadRight($maxNameLength, '.')
        }

        Write-White -message "$textInfo " -noNewLine
        Write-Color -message $statusText -foreColor $ext.color
    }

    New-Line
    Show-Message -message "Link: $($result.link)"
    Show-Message -message "Path: $($result.path)"

    return 0
}

function Invoke-List {
    param ($arguments)

    if ($arguments -contains '--update') {
        $code = Update-InstalledPHPVersionsCache

        if ($code -eq 0) {
            Show-LabelledSuccess -message 'Installed PHP versions cache updated successfully.'
        } else {
            Show-LabelledError -message 'Failed to update the installed PHP versions cache.'
        }

        return $code
    }

    $conflicts = @(Get-ArgumentOptionConflicts -arguments $arguments)
    if ($conflicts.Count -gt 0) {
        foreach ($conflict in $conflicts) {
            Show-LabelledWarning -message "Conflicting $($conflict.name) options: $($conflict.values -join ', '). Specify only one." -noNewLine
        }
        return -1
    }

    $arch = Resolve-Arch -arguments $arguments
    $buildType = Resolve-BuildType -arguments $arguments

    $sourceSelection = Resolve-Source -arguments $arguments
    if ($sourceSelection.conflicts.Count -gt 0) {
        Show-LabelledWarning -message "Conflicting source options: $($sourceSelection.conflicts -join ', '). Specify only one."
        return -1
    }

    $source = $sourceSelection.value
    if ($source -and $source -notin @('releases', 'archives')) {
        Show-LabelledWarning -message "Invalid source '$source'. Use '--source=releases' or '--source=archives'."
        return -1
    }

    $straySource = $arguments | Where-Object -FilterScript { $_ -in @('releases', 'archives') } | Select-Object -First 1
    if ($straySource) {
        Show-LabelledWarning -message "Use '--source=$straySource' to filter available versions."
        return -1
    }

    $available = $arguments -contains 'available'

    if ($source -and -not $available) {
        Show-LabelledWarning -message "'--source=$source' can only be used together with 'available'."
        return -1
    }

    $term = ($arguments | Where-Object -FilterScript { $_ -match '^--search=(.+)$' }) -replace '^--search=', ''
    $result = Get-PHPVersionsList -available $available -term $term -arch $arch -buildType $buildType -source $source

    return $result
}

function Invoke-Install {
    param ($arguments)

    $conflicts = @(Get-ArgumentOptionConflicts -arguments $arguments)
    if ($conflicts.Count -gt 0) {
        foreach ($conflict in $conflicts) {
            Show-LabelledWarning -message "Conflicting $($conflict.name) options: $($conflict.values -join ', '). Specify only one." -noNewLine
        }
        return -1
    }

    $arch = Resolve-Arch -arguments $arguments
    $buildType = Resolve-BuildType -arguments $arguments

    $version = $arguments[0]
    if ($version -eq 'auto') {
        $result = Select-PHPVersionAutomatically
        if (-not $result.version) {
            Show-LabelledError -message $result.message
            return -1
        }

        if ($result.code -eq 0) {
            Show-LabelledInfo -message $result.message
            return -1
        }

        return (Install-PHP -version $result.version -arch $arch -buildType $buildType)
    }

    if ($version -eq 'latest') {
        $latestVersion = Get-LatestPHPVersion -arch $arch -buildType $buildType
        if (-not $latestVersion) {
            Show-LabelledError -message 'Failed to find the latest PHP version!'
            return -1
        }

        if (-not $latestVersion.version) {
            Show-LabelledWarning -message 'Please provide a PHP version to install'
            return -1
        }

        Show-Message -message "`nLatest available PHP version is $($latestVersion.version)"

        return (Install-PHP -version $latestVersion.version -arch $arch -buildType $buildType)
    }

    $versions = Resolve-VersionsFromArguments -arguments $arguments

    if ($versions.Count -eq 0) {
        Show-LabelledWarning -message 'Please provide a PHP version to install'
        return -1
    }

    $codes = @()
    foreach ($version in $versions) {
        $codes += Install-PHP -version $version -arch $arch -buildType $buildType
    }

    if ($codes | Where-Object -FilterScript { $_ -ne 0 }) { return -1 }
    return 0
}

function Invoke-Use {
    param ($arguments)

    $version = $arguments[0]

    if (-not $version) {
        Show-LabelledWarning -message 'Please provide a PHP version to use' -noNewLine
        return -1
    }

    if ($version -eq 'auto') {
        $result = Select-PHPVersionAutomatically
        if (-not $result.version) {
            Show-LabelledError -message $result.message
            return -1
        }

        if ($result.code -ne 0) {
            Show-LabelledInfo -message $result.message
            return -1
        }

        $version = $result.version
    }

    return (Update-PHPVersion -version $version)
}

function Invoke-Uninstall {
    param ($arguments)

    $versions = Resolve-VersionsFromArguments -arguments $arguments

    if ($versions.Count -eq 0) {
        Show-LabelledWarning -message 'Please provide a PHP version to uninstall'
        return -1
    }

    $remainingArgs = $arguments | Where-Object -FilterScript { $_ -notin $versions }
    $skipConfirmation = [bool]($remainingArgs | Where-Object -FilterScript { @('-y', '--yes') -contains $_ } | Select-Object -First 1)

    $results = @()
    foreach ($version in $versions) {
        $result = Uninstall-PHP -version $version -skipConfirmation $skipConfirmation
        $results += $result
    }

    if ($results | Where-Object -FilterScript { $_ -ne 0 }) { return -1 }
    return 0
}

function Invoke-Ini {
    param ($arguments)

    $action = $arguments[0]
    if (-not $action) {
        Show-LabelledWarning -message "Please specify an action for 'pvm ini'. Use 'info', 'set', 'get', 'status', 'enable', 'disable', 'add', 'remove', 'ext', 'backup' or 'restore'."
        return -1
    }

    $remainingArgs = if ($arguments.Count -gt 1) { $arguments[1..($arguments.Count - 1)] } else { @() }

    return (Invoke-IniAction -action $action -params $remainingArgs)
}

function Invoke-Profile {
    param ($arguments)

    $action = $arguments[0]

    if (-not $action) {
        Show-LabelledWarning -message "Please specify an action for 'pvm profile'. Use 'save', 'load', 'list', 'show', 'delete', 'clear', 'export', or 'import'."
        return -1
    }

    $remainingArgs = if ($arguments.Count -gt 1) { $arguments[1..($arguments.Count - 1)] } else { @() }

    $action = Resolve-Alias -alias $action

    Write-White -message "`nPath : $($Global:PVMConfig.paths.directories.profiles)"
    switch ($action.ToLower()) {
        'save' {
            if ($remainingArgs.Count -eq 0) {
                Show-LabelledWarning -message 'Please provide a profile name: pvm profile save <name> [description]'
                return -1
            }
            $profileName = if ($remainingArgs.Count -gt 1) { $remainingArgs[0] } else { $remainingArgs }
            $description = if ($remainingArgs.Count -gt 1) { ($remainingArgs[1..($remainingArgs.Count - 1)] -join ' ') } else { $null }
            return (Save-PHPProfile -profileName $profileName -description $description)
        }
        'load' {
            if ($remainingArgs.Count -eq 0) {
                Show-LabelledWarning -message 'Please provide a profile name: pvm profile load <name>'
                return -1
            }
            $profileName = if ($remainingArgs.Count -gt 1) { $remainingArgs[0] } else { $remainingArgs }
            return (Use-PHPProfile -profileName $profileName)
        }
        'list' {
            return (Show-PHPProfiles)
        }
        'show' {
            if ($remainingArgs.Count -eq 0) {
                Show-LabelledWarning -message 'Please provide a profile name: pvm profile show <name>'
                return -1
            }
            $profileName = if ($remainingArgs.Count -gt 1) { $remainingArgs[0] } else { $remainingArgs }

            return (Show-PHPProfile -profileName $profileName)
        }
        'delete' {
            if ($remainingArgs.Count -eq 0) {
                Show-LabelledWarning -message 'Please provide a profile name: pvm profile delete <name>'
                return -1
            }

            $profileName = if ($remainingArgs.Count -gt 1) { $remainingArgs[0] } else { $remainingArgs }
            $skipConfirmation = [bool]($remainingArgs | Where-Object -FilterScript { @('-y', '--yes') -contains $_ } | Select-Object -First 1)
            return (Remove-PHPProfile -profileName $profileName -skipConfirmation $skipConfirmation)
        }
        'clear' {
            $skipConfirmation = [bool]($remainingArgs | Where-Object -FilterScript { @('-y', '--yes') -contains $_ } | Select-Object -First 1)
            return (Clear-PHPProfiles -skipConfirmation $skipConfirmation)
        }
        'export' {
            if ($remainingArgs.Count -eq 0) {
                Show-LabelledWarning -message 'Please provide a profile name: pvm profile export <name> [path]'
                return -1
            }

            $profileName = if ($remainingArgs.Count -gt 1) { $remainingArgs[0] } else { $remainingArgs }
            $exportPath = if ($remainingArgs.Count -gt 1) { $remainingArgs[1] } else { $null }

            return (Export-PHPProfile -profileName $profileName -exportPath $exportPath)
        }
        'import' {
            if ($remainingArgs.Count -eq 0) {
                Show-LabelledWarning -message 'Please provide a file path: pvm profile import <path> [name]'
                return -1
            }
            $importPath = if ($remainingArgs.Count -gt 1) { $remainingArgs[0] } else { $remainingArgs }
            $profileName = if ($remainingArgs.Count -gt 1) { $remainingArgs[1] } else { $null }

            return (Import-PHPProfile -importPath $importPath -profileName $profileName)
        }
        default {
            Show-LabelledError -message "Unknown action '$action'. Use 'save', 'load', 'list', 'show', 'delete', 'clear', 'export', or 'import'."
            return -1
        }
    }
}

function Invoke-Cert {
    param ($arguments)

    if ($arguments.Count -eq 0) {
        Show-LabelledWarning -message "`nPlease specify 'bundle' or 'local' ('pvm cert bundle')."
        return -1
    }

    switch ($arguments[0].ToLower()) {
        'bundle' {
            if ($arguments.Count -gt 1) {
                Show-LabelledError -message "`n'pvm cert bundle' does not accept additional arguments."
                return -1
            }
            return Update-PHPCertificateBundle
        }
        'local' {
            if ($arguments.Count -gt 2) {
                Show-LabelledError -message "`nUsage: pvm cert local [hostname]"
                return -1
            }
            $hostName = if ($arguments.Count -eq 2) { $arguments[1] } else { 'localhost' }
            return New-LocalPHPCertificate -hostName $hostName
        }
        default {
            Show-LabelledError -message "`nUnknown certificate action '$($arguments[0])'. Use 'bundle' or 'local'."
            return -1
        }
    }
}

function Invoke-Info {
    param ($arguments)

    $currentPHP = Get-CurrentPHPVersion
    $installedPHP = Get-OrUpdateCache -cacheFileName 'installed_php_versions' -depth 1 -compute {
        return Get-InstalledPHPVersionsFromDisk
    }
    $currentPhpVersion = 'Not Set'
    $currentPhpPath = 'Not Set'
    if ($currentPHP) {
        if ($currentPHP.version) {
            $currentPhpVersion = $currentPHP.version
            if ($currentPHP.arch -and $currentPHP.buildType) {
                $currentPhpVersion = "$currentPhpVersion ($($currentPHP.arch) $($currentPHP.buildType))"
            }
        }

        if ($currentPHP.path) {
            $currentPhpPath = $currentPHP.path
        }
    }

    $config = [ordered]@{
        'PVM Version'      = $Global:PVMConfig.version
        'PVM Root'         = $Global:PVMConfig.rootPath
        'Storage Path'     = $Global:PVMConfig.paths.directories.storage
        'Current PHP'      = $currentPhpVersion
        'Real PHP Path'    = $currentPhpPath
        'Active PHP Path'  = $Global:PVMConfig.env.PHP_CURRENT_VERSION_PATH
        'Installed PHPs'   = @($installedPHP).Count
        'Cache TTL'        = "$($Global:PVMConfig.env.CACHE_MAX_HOURS) hours"
        'Profiles'         = @(Get-ProfileFiles).Count
        'Cached Files'     = @(Get-CacheFiles).Count
    }
    $allKeys = $config.Keys + $Global:PVMConfig.paths.directories.Keys + $Global:PVMConfig.paths.files.Keys + $Global:PVMConfig.env.Keys
    $maxNameLength = ($allKeys | Measure-Object -Maximum Length).Maximum + ($Global:PVMConfig.env.MIN_PAD_RIGHT_LENGTH * 2)

    Show-Info -message "`n`nPVM status:`n"
    foreach ($entry in $config.GetEnumerator()) {
        $key = "$($entry.Key) ".PadRight($maxNameLength, '.')
        Show-Message -message "- $key $($entry.Value)"
    }

    if ($arguments -contains '--verbose') {
        $PVM_PATHS = [ordered]@{}
        $PVM_PATHS['Current PHP Path'] = $Global:PVMConfig.env.PHP_CURRENT_VERSION_PATH
        foreach ($entry in $Global:PVMConfig.paths.directories.GetEnumerator()) {
            $PVM_PATHS[$entry.Key] = $entry.Value
        }
        foreach ($entry in $Global:PVMConfig.paths.files.GetEnumerator()) {
            $PVM_PATHS[$entry.Key] = $entry.Value
        }

        Show-Info -message "`n`nPVM paths:`n"
        foreach ($entry in $PVM_PATHS.GetEnumerator()) {
            $key = "$($entry.Key) ".PadRight($maxNameLength, '.')
            $value = if ($entry.Value -eq $Global:PVMConfig.rootPath) { $Global:PVMConfig.rootPath } else { $entry.Value.Replace("$($Global:PVMConfig.rootPath)\", '') }
            Show-Message -message "- $key $value"
        }

        Show-Info -message "`n`nPVM environment variables:`n"
        foreach ($entry in $Global:PVMConfig.env.GetEnumerator()) {
            $key = "$($entry.Key) ".PadRight($maxNameLength, '.')
            Show-Message -message "- $key $($entry.Value)"
        }
    }

    return 0
}

function Invoke-Aliases {
    $aliases = Get-Aliases

    if ($aliases.Count -eq 0) {
        Show-LabelledError -message 'No aliases found.'
        return -1
    }

    Write-Cyan -message "`n`nAvailable Aliases: ($($aliases.Count))" -underlined
    $maxAliasLength = ($aliases.Keys | Measure-Object -Maximum Length).Maximum + ($Global:PVMConfig.env.MIN_PAD_RIGHT_LENGTH * 2)
    $aliases.Keys | ForEach-Object -Process {
        $alias = "$_ ".PadRight($maxAliasLength, '.')
        $command = $aliases[$_]

        Show-Message -message "  $alias $command"
    }

    return 0
}

function Invoke-Log {
    param ($arguments)

    if ($arguments -contains '--clear') {
        $content = Get-ContentWrapper -path $Global:PVMConfig.paths.files.logError
        if (-not $content) {
            Show-LabelledSuccess -message 'Log already cleared!'
            return 0
        }

        $skipConfirmation = [bool]($arguments | Where-Object -FilterScript { @('-y', '--yes') -contains $_ } | Select-Object -First 1)
        if (-not $skipConfirmation) {
            $response = Read-HostLabelled -prompt 'Are you sure you want to clear the log? (y/n)' -label 'Confirm'
            if (Test-NoResponse -response $response) {
                Write-Gray -message "`nLog clearing cancelled"
                return -1
            }
        }

        $code = Clear-ContentWrapper -path $Global:PVMConfig.paths.files.logError
        if ($code -ne 0) {
            Show-LabelledError -message "Failed to clean log file! Here is the path to do it manually, '$($Global:PVMConfig.paths.files.logError)'"
            return -1
        }

        Show-LabelledSuccess -message 'Log cleared Successfully'
        return 0
    }

    $pageSizeArg = $arguments | Where-Object -FilterScript { $_ -match '^--pageSize=(.+)$' }
    if ($pageSizeArg) {
        $pageSize = $pageSizeArg -replace '^--pageSize=', ''
    } else {
        $pageSize = $Global:PVMConfig.env.DEFAULT_LOG_PAGE_SIZE
    }

    $term = ($arguments | Where-Object -FilterScript { $_ -match '^--search=(.+)$' }) -replace '^--search=', ''

    return (Show-Log -pageSize $pageSize -term $term)
}

function Invoke-Repair {
    $codes = @()
    $codes += Initialize-EnvironmentDirectoriesAndFiles

    $envCode = New-EnvFile
    if ($envCode -eq 0) { Wait-ForEnvEdit }
    $codes += if ($envCode -eq -1) { -1 } else { 0 }

    if ($codes | Where-Object -FilterScript { $_ -ne 0 }) { return -1 }
    return 0
}

function Invoke-Cache {
    param ($arguments)

    $action = $arguments[0]

    if (-not $action) {
        Show-LabelledWarning -message "Please specify an action for 'pvm cache'. Use 'list', 'show', 'delete', 'clear'."
        return -1
    }

    $remainingArgs = if ($arguments.Count -gt 1) { $arguments[1..($arguments.Count - 1)] } else { @() }

    $action = Resolve-Alias -alias $action

    Write-White -message "`nPath : $($Global:PVMConfig.paths.directories.cache)"
    switch ($action.ToLower()) {
        'list' {
            return (Show-CacheFiles)
        }
        'show' {
            if ($remainingArgs.Count -eq 0) {
                Show-LabelledWarning -message 'Please provide a cache name: pvm cache show <name>'
                return -1
            }
            $cacheName = if ($remainingArgs.Count -gt 1) { $remainingArgs[0] } else { $remainingArgs }
            return (Show-CachedData -cacheName $cacheName)
        }
        'delete' {
            if ($remainingArgs.Count -eq 0) {
                Show-LabelledWarning -message 'Please provide a cache name: pvm cache delete <name>'
                return -1
            }

            $cacheName = if ($remainingArgs.Count -gt 1) { $remainingArgs[0] } else { $remainingArgs }
            $skipConfirmation = [bool]($remainingArgs | Where-Object -FilterScript { @('-y', '--yes') -contains $_ } | Select-Object -First 1)
            return (Remove-CacheFile -cacheName $cacheName -skipConfirmation $skipConfirmation)
        }
        'clear' {
            $skipConfirmation = [bool]($remainingArgs | Where-Object -FilterScript { @('-y', '--yes') -contains $_ } | Select-Object -First 1)
            return (Clear-CacheFiles -skipConfirmation $skipConfirmation)
        }
        default {
            Show-LabelledError -message "Unknown action '$action'. Use 'list', 'show', 'delete', or 'clear'."
            return -1
        }
    }
}

function Invoke-Update {
    param ($arguments)

    $checkOnly = $arguments -contains '--check'

    $result = Update-PVM -checkOnly:$checkOnly

    $status = (Get-StatusTable)[$result.status]
    Show-LabelledMessage -label $status.label -message $result.message -backColor $status.color -foreColor $status.contrastColor

    return $result.code
}

function Invoke-Test {
    param ($arguments)

    if (Test-PathInvalidOrNotUnderProjectRoot -path $Global:PVMConfig.paths.directories.testDrive) {
        Show-LabelledError -message "Test drive is not valid: $($Global:PVMConfig.paths.directories.testDrive)"
        return -1
    }

    $options = @{
        exclude   = $null
        verbosity = $Global:PVMConfig.test.verbosity.default
        coverage  = $Global:PVMConfig.test.coverage.enabled
        target    = $Global:PVMConfig.test.coverage.default
        tag       = $null
        sortBy    = $null
        groupBy   = $null
    }
    $exclude = $null
    $pesterVersion = $null
    $testsNames = $arguments | Where-Object -FilterScript {
        if (($_ -join (',') -match '^--exclude=(.+)$')) {
            $exclude = $Matches[1] -split ','
            return $false
        }
        if ($_ -match '^--sort=(.+)$') {
            $options.sortBy = $Matches[1]
            return $false
        }
        if ($_ -match '^--group=(.+)$') {
            $options.groupBy = $Matches[1]
            return $false
        }
        if ($_ -match '^--tag=(.+)$') {
            $options.tag = $Matches[1]
            return $false
        }
        if ($_ -match '^--coverage(?:=(\-?\d+(?:\.\d+)?))?$') {
            $options.coverage = $true
            if ($Matches[1]) {
                $options.target = [decimal] $Matches[1]
            }
            return $false
        }
        if ($_ -match '^--verbosity=(.+)$') {
            $options.verbosity = $Matches[1]
            return $false
        }
        if ($_ -match '^--pester=(.+)$') {
            $pesterVersion = $Matches[1]
            return $false
        }
        if ($_ -match '^--mute') {
            $Global:PVMConfig.env.SOUNDS_DISABLED = $true
            return $false
        }
        if ($_ -match '^-{1,2}') {
            return $false
        }
        return $true
    }

    if ($options.target -lt 0 -or $options.target -gt 100) {
        Show-LabelledWarning -message "`nInvalid coverage value : $($options.target) | Min: 0, Max: 100"
        return -1
    }

    return (Initialize-Tests -testsNames $testsNames -options $options -exclude $exclude -pesterVersion $pesterVersion)
}

function Invoke-Run {
    param ($arguments)

    if ($arguments -contains '--list') {
        Show-Scripts
        return 0
    }

    if (Test-PathInvalidOrNotUnderProjectRoot -path $Global:PVMConfig.paths.directories.testDrive) {
        Show-LabelledError -message "Test drive is not valid: $($Global:PVMConfig.paths.directories.testDrive)"
        return -1
    }

    $scriptName = $arguments[0]

    $files = $arguments | Where-Object -FilterScript {
        if ($_ -eq $scriptName) {
            return $false
        }
        if ($_ -match '^--mute') {
            $Global:PVMConfig.env.SOUNDS_DISABLED = $true
            return $false
        }
        if ($_ -match '^-{1,2}') {
            return $false
        }
        return $true
    }

    return (Invoke-RunScripts -scriptName $scriptName -files $files)
}
