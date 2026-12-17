
function Get-LatestPHPVersion {
    param ($arch = $null, $buildType = $null)

    try {
        $versionsList = Get-OrUpdateCache -cacheFileName 'latest_php_versions' -compute {
            return Show-SpinnerWhileJob -scriptBlock {
                $urls = Get-SourceUrls
                $allVersions = @()

                foreach ($key in $urls.Keys) {
                    try {
                        $url = $urls[$key]
                        $allVersions += @(Get-LatestPHPVersionFromUrl -url $url)
                    } catch {
                        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to get latest PHP version from $url"; exception = $_ }
                        continue
                    }
                }

                return @{ pvmData = $allVersions }
            } -rethrow $true
        }

        if ($arch) {
            $versionsList = $versionsList | Where-Object -FilterScript { $_.arch -eq $arch }
        }
        if ($buildType) {
            $versionsList = $versionsList | Where-Object -FilterScript { $_.buildType -eq $buildType }
        }

        $latest = $versionsList | Sort-Object -Property { [version]$_.version } -Descending | Select-Object -First 1

        return $latest
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to get latest PHP version"; exception = $_ }
        return $null
    }
}

function Get-LatestPHPVersionFromUrl {
    param ($url)

    try {
        $html = Invoke-WebRequestWrapper -uri $url
        $links = $html.Links

        $allUrlVersions = [System.Collections.Generic.List[object]]::new()
        foreach ($link in $links) {
            if (-not $link.href) { continue }
            if ($link.href -match 'php-debug') { continue }
            if ($link.href -match 'php-devel') { continue }
            if ($link.href -notmatch 'php-\d+(\.\d+)*-(?:nts-)?win.*\.zip$') { continue }

            $version = $link.href -replace '/downloads/releases/archives/|/downloads/releases/|php-|-nts|-Win.*|\.zip', ''
            $fileName = $link.href -split '/'
            $fileName = $fileName[$fileName.Count - 1]
            $allUrlVersions.Add(@{
                href      = $link.href
                version   = $version
                fileName  = $fileName
                buildType = if ($fileName -match 'nts') { 'NTS' } else { 'TS' }
                arch      = ($fileName -replace '.*\b(x64|x86)\b.*', '$1')
            })
        }

        return $allUrlVersions
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to get latest PHP version from $url"; exception = $_ }
        return @()
    }
}

function Get-PHPVersions {
    param ($version, $arch = $null, $buildType = $null)

    try {
        Show-Message -message "`nLoading the matching versions..."

        $fetchedVersionsGrouped = Get-PHPListToInstall

        if (Test-HasNoData -data $fetchedVersionsGrouped) {
            Show-Error -message "`nNo PHP versions found in the source. Please check your internet connection or the source URLs."
            return @{}
        }

        if ((Test-HasNoData -data $fetchedVersionsGrouped.Archives) -and (Test-HasNoData -data $fetchedVersionsGrouped.Releases)) {
            Show-Error -message "`nNo PHP versions found in the source. Please check your internet connection or the source URLs."
            return @{}
        }

        $fetchedVersions = [ordered]@{}
        $found = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

        $fetchedVersionsGrouped.PSObject.Properties | ForEach-Object -Process {
            $searchResult = $_.Value | Where-Object -FilterScript {
                (($_.version -eq $version) -or ($_.version -like "$version.*")) -and
                (($null -eq $arch) -or ($_.arch -eq $arch)) -and
                (($null -eq $buildType) -or ($_.buildType -eq $buildType))
            }

            if ($searchResult -and $searchResult.Count -ne 0) {
                $filteredVersions = @()
                $searchResult | ForEach-Object -Process {
                    if ($found.Add($_.link)) {
                        $filteredVersions += @{
                            href      = $_.link
                            version   = $_.version
                            fileName  = $_.fileName
                            buildType = $_.buildType
                            arch      = $_.arch
                        }
                    }
                }

                if ($filteredVersions.Count -gt 0) {
                    $fetchedVersions[$_.Name] = $filteredVersions
                }
            }
        }

        return $fetchedVersions
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to get PHP versions"; exception = $_ }
        return @{}
    }
}

function Get-PHP {
    param ($versionObject)

    $temporaryDirectory = $null
    try {
        $fileName = $versionObject.fileName
        $version = $versionObject.version
        $buildType = $versionObject.buildType
        $arch = $versionObject.arch

        $result = Test-DownloadPrerequisites -url $versionObject.href -minimumFreeSpaceMB $Global:PVMConfig.env.MIN_PHP_INSTALL_FREE_SPACE_MB
        if (-not $result -or -not $result.temporaryDirectory) {
            Write-Color -message "`n$($result.message)" -foreColor $result.color
            return $null
        }

        Show-Info -message "`nDownloading PHP $version ($buildType $arch)... ($($result.sizeMB) MB)"

        $temporaryDirectory = $result.temporaryDirectory
        $downloadPath = Get-RemoteFile -url $versionObject.href -destinationPath "$temporaryDirectory\$fileName"

        if (-not $downloadPath) {
            return @{ downloadPath = $null; temporaryDirectory = $temporaryDirectory; success = $false }
        }

        Show-Message -message "`nVerifying SHA256 hash..."
        $sha256Url = "$($Global:PVMConfig.links.phpWinReleases)/sha256sum.txt"
        $sha256Hashes = Get-SHA256HashesFromRemote -url $sha256Url

        if ($sha256Hashes.Count -eq 0) {
            Show-Warning -message 'Failed to download SHA256 hashes. Skipping verification.'
            return @{ downloadPath = $downloadPath; temporaryDirectory = $temporaryDirectory; success = $true }
        }

        $expectedHash = $sha256Hashes[$fileName]
        if ([string]::IsNullOrWhiteSpace($expectedHash)) {
            Show-Warning -message "SHA256 hash not found for '$fileName'. Skipping verification."
            return @{ downloadPath = $downloadPath; temporaryDirectory = $temporaryDirectory; success = $true }
        }

        $hashValid = Test-SHA256HashValid -filePath $downloadPath -expectedHash $expectedHash
        if (-not $hashValid) {
            Show-Error -message "SHA256 hash verification failed for '$fileName'. The file may be corrupted or tampered with."
            $null = Remove-ItemWrapper -path $downloadPath
            return $null
        }

        Show-Success -message 'SHA256 hash verified successfully.'

        return @{ downloadPath = $downloadPath; temporaryDirectory = $temporaryDirectory; success = $true }
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to download PHP version $($versionObject.version)"; exception = $_ }
        if ($temporaryDirectory) {
            $null = Remove-ItemWrapper -path $temporaryDirectory
        }
        return $null
    }
}

function Expand-AndConfigurePHP {
    param ($path, $fileNamePath)

    try {
        $null = Remove-ItemWrapper -path $fileNamePath

        $code = Expand-Zip -zipPath $path -extractPath $fileNamePath -deleteZipAfter $true
        if ($code -ne 0) {
            return -1
        }

        $iniCandidates = @(
            'php.ini-development',
            'php.ini-production',
            'php.ini-recommended',
            'php.ini-dist'
        )
        foreach ($candidate in $iniCandidates) {
            if (Test-FileExists -path "$fileNamePath\$candidate") {
                $null = Copy-ItemWrapper -path "$fileNamePath\$candidate" -destination "$fileNamePath\php.ini"
                break
            }
        }

        return 0
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to extract and configure PHP from $path"; exception = $_ }
        return -1
    }
}

function Set-Opcache {
    param ($version, $phpPath)

    try {
        Show-Message -message "`nConfiguring Opcache..."

        $phpIniPath = "$phpPath\php.ini"
        if (Test-FileNotExists -path $phpIniPath) {
            Show-Error -message "`nphp.ini not found at: $phpIniPath"
            return -1
        }

        $phpIniContent = Get-ContentWrapper -path $phpIniPath
        $phpIniContent = $phpIniContent | ForEach-Object -Process {
            $_ -replace '^\s*;\s*(extension_dir\s*=.*"ext")', '$1' `
                -replace '^\s*;\s*(zend_extension\s*=\s*(?:php_)?opcache(?:\.dll)?\s*)$', '$1' `
                -replace '^\s*;\s*(opcache\.enable\s*=\s*\d+)', '$1' `
                -replace '^\s*;\s*(opcache\.enable_cli\s*=\s*\d+)', '$1'
        }
        $code = Set-ContentWrapper -path $phpIniPath -value $phpIniContent
        if ($code -ne 0) {
            Show-Error -message "`nFailed to configured Opcache for PHP version $version!"
            return -1
        }

        Show-Success -message "`nOpcache configured successfully for PHP version $version"
        return 0
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to enable opcache for PHP at $phpPath"; exception = $_ }
        Show-Error -message "`nFailed to enable opcache for PHP version $version"
        return -1
    }
}

function Set-TempDirectories {
    param ($version, $phpPath)

    try {
        $tmp = "$phpPath\tmp"
        $code = New-Directory -path $tmp
        if ($code -ne 0) {
            Show-Error -message "`nFailed to create temp directory for PHP version $version at '$tmp'"
            return -1
        }

        $phpIniPath = "$phpPath\php.ini"
        if (Test-FileNotExists -path $phpIniPath) {
            Show-Error -message "`nphp.ini not found at: '$phpIniPath'"
            return -1
        }

        $phpIniContent = Get-ContentWrapper -path $phpIniPath
        $phpIniContent = $phpIniContent | ForEach-Object -Process {
            if ($_ -match '^\s*;?\s*upload_tmp_dir\s*=') {
                "upload_tmp_dir=`"$tmp`""
            } elseif ($_ -match '^\s*;?\s*sys_temp_dir\s*=') {
                "sys_temp_dir=`"$tmp`""
            } else {
                $_
            }
        }

        $code = Set-ContentWrapper -path $phpIniPath -value $phpIniContent
        if ($code -ne 0) {
            Show-Error -message "`nFailed to set temp directories for PHP version $version"
            return -1
        }

        Show-Success -message "`nTemp directories set successfully for PHP version $version"
        return 0;
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to set temp directories for PHP at $phpPath"; exception = $_ }
        Show-Error -message "`nFailed to set temp directories for PHP version $version"
        return -1
    }
}

function Select-Version {
    param ($matchingVersions, $version, $arch = $null, $buildType = $null)

    $matchingVersionsPartialList = [ordered]@{}
    $matchingVersions.GetEnumerator() | ForEach-Object -Process {
        $matchingVersionsPartialList[$_.Key] = $_.Value | Select-Object -Last $Global:PVMConfig.env.DEFAULT_PARTIAL_LIST_SIZE
    }
    $matchingKeys = @($matchingVersions.Values | ForEach-Object { $_ } | Where-Object -FilterScript { $_ })

    if ($matchingKeys.Count -eq 1) {
        $selectedVersionObject = $matchingKeys[0]
    } else {
        $text = "`nMatching PHP versions for $version"
        if ($null -ne $arch) {
            $text += " $arch"
        }
        if ($null -ne $buildType) {
            $text += " $buildType"
        }
        Write-Cyan -message $text -underlined
        $index = 0
        $matchingVersionsPartialList.GetEnumerator() |
            Sort-Object -Property Key |
            ForEach-Object -Process {
                $key = $_.Key
                $versionsList = $_.Value
                if ($versionsList.Length -eq 0) {
                    return
                }
                Show-Message -message "`n$key ($($versionsList.Count))" -underlined
                $versionsList | ForEach-Object -Process {
                    $_ | Add-Member -NotePropertyName 'index' -NotePropertyValue $index -Force
                    Show-Message -message " [$index] $($_.version) $($_.arch) $($_.buildType)"
                    $index++
                }
            }

        $msg = "`nThis is a partial list (latest matches only). For the complete list, visit:"
        $msg += "`n Releases : $($Global:PVMConfig.links.phpWinReleases)"
        $msg += "`n Archives : $($Global:PVMConfig.links.phpWinArchives)"
        Write-Gray -message $msg

        $selectedVersionInput = Read-HostLabelled -prompt 'Enter the [number] of your selection (or press Enter to cancel)' -label 'Options' -notifyUser
        if (-not $selectedVersionInput) {
            return $null
        }

        $selectedVersionObject = $matchingVersionsPartialList.GetEnumerator() | ForEach-Object -Process {
            $_.Value | Where-Object -FilterScript {
                $_.index -eq $selectedVersionInput
            }
        }
    }

    if (-not $selectedVersionObject) {
        Show-LabelledError -message "No matching version found for '$selectedVersionInput'."
        return $null
    }

    return $selectedVersionObject
}

function Install-PHP {
    param ($version, $arch = $null, $buildType = $null)

    $temporaryDirectory = $null
    $phpInstallPath = $null
    $success = $false
    try {
        $foundInstalledVersions = Get-MatchingPHPVersions -version $version

        if ($foundInstalledVersions -and $version -match '^(\d+)(?:\.(\d+))?') {
            $familyVersion = $matches[0]
            $currentVersion = Get-CurrentPHPVersion
            Write-Cyan -message "`nOther versions from the $familyVersion.x family are available:" -underlined
            $maxNameLength = ($foundInstalledVersions.version | Measure-Object -Maximum Length).Maximum + ($Global:PVMConfig.env.MIN_PAD_RIGHT_LENGTH * 2)
            $foundInstalledVersions | ForEach-Object -Process {
                $versionNumber = $_.version
                $isCurrent = ''
                $metaData = ''
                if ($_.arch) {
                    $metaData += $_.arch + ' '
                }
                if ($_.buildType) {
                    $metaData += $_.buildType
                }
                if (Test-TwoPHPVersionsEqual -version1 $currentVersion -version2 $_) {
                    $isCurrent = '(Current)'
                }
                $metaData = $metaData.Trim()
                $versionNumber = "$versionNumber ".PadRight($maxNameLength, '.')
                Show-Message -message " $versionNumber $metaData $isCurrent"
            }
            $response = Read-HostLabelled -prompt "Would you like to install another version from the $familyVersion.x ? (y/n)" -label 'Question'
            if (Test-NoResponse -response $response) {
                Write-Gray -message "`nInstallation cancelled"
                return -1
            }
            $version = $familyVersion
        }

        $matchingVersions = Get-PHPVersions -version $version -arch $arch -buildType $buildType

        if ($matchingVersions.Count -eq 0) {
            $msg = "No matching PHP versions found for '$version', Check one of the following:"
            $msg += "`n- Ensure the version is correct."
            $msg += "`n- Check your internet connection or the source URL."
            $msg += "`n- Use 'pvm list available' to see available versions."
            $msg += "`n- If you are trying to install a version that was announced recently, it may not be available for download yet."

            Show-LabelledError -message $msg
            return -1
        }

        $selectedVersionObject = Select-Version -matchingVersions $matchingVersions -version $version -arch $arch -buildType $buildType
        if (-not $selectedVersionObject) {
            Write-Gray -message "`nInstallation cancelled"
            return -1
        }

        if (Test-PHPVersionInstalled -version $selectedVersionObject) {
            $message = "Version '$($selectedVersionObject.version)' already installed"
            $message += "`nRun: pvm use $($selectedVersionObject.version)"
            Write-Gray -message $message
            return -1
        }

        $downloadStatus = Get-PHP -versionObject $selectedVersionObject
        if ($downloadStatus) {
            $temporaryDirectory = $downloadStatus.temporaryDirectory
        }
        if (-not $downloadStatus -or $downloadStatus.success -eq $false) {
            Show-LabelledError -message "Failed to download PHP version $($selectedVersionObject.version)"
            return -1
        }

        $downloadPath = $downloadStatus.downloadPath
        Show-Message -message "`nExtracting the downloaded zip ..."
        $phpDirectoryName = "$($selectedVersionObject.version)_$($selectedVersionObject.buildType)_$($selectedVersionObject.arch)"
        $phpInstallPath = "$($Global:PVMConfig.paths.directories.php)\$phpDirectoryName"
        $code = Expand-AndConfigurePHP -path $downloadPath -fileNamePath $phpInstallPath

        if ($code -ne 0) {
            Show-LabelledError -message "Failed to extract PHP version $($selectedVersionObject.version)"
            return -1
        }

        if (Test-FileNotExists -path "$phpInstallPath\php.ini") {
            Show-LabelledError -message "Failed to find php.ini for PHP version $($selectedVersionObject.version)"
            return -1
        }

        $null = Set-Opcache -version $selectedVersionObject.version -phpPath $phpInstallPath

        $null = Set-TempDirectories -phpPath $phpInstallPath

        $null = Update-InstalledPHPVersionsCache

        $message = "`nPHP $($selectedVersionObject.version) installed successfully at: '$phpInstallPath'"
        $message += "`nRun 'pvm use $($selectedVersionObject.version)' to use this version"
        Show-LabelledSuccess -message $message

        $success = $true
        return 0
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to install PHP version $version"; exception = $_ }
        Show-LabelledError -message "Failed to install PHP version $version"
        return -1
    } finally {
        if ($temporaryDirectory) {
            $null = Remove-ItemWrapper -path $temporaryDirectory
        }
        if (-not $success -and $phpInstallPath) {
            $null = Remove-ItemWrapper -path $phpInstallPath
        }
    }
}
