
function Get-ExtensionHandlers {
    return @{
        SourceHandlers = @{
            'xdebug.org' = @{
                SupportedExtensions = @('xdebug')
                ResolveLinks = {
                    param ($extName)

                    $currentVersionObj = Get-CurrentPHPVersion
                    $currentVersion = $currentVersionObj.version -replace '^(\d+\.\d+)\..*$', '$1'

                    $handler = Get-SourceHandler -sourceUrl 'xdebug.org'
                    if (-not $handler) {
                        return @{ extName = 'xdebug'; data = $null; source = 'xdebug.org' }
                    }

                    $formattedList = & $handler.GetPackages -version $currentVersion
                    if ($null -eq $formattedList) {
                        return @{ extName = 'xdebug'; data = $null; source = 'xdebug.org' }
                    }

                    return @{
                        extName = $extName
                        data    = $formattedList
                        source  = 'xdebug.org'
                    }
                }
                GetPackages = {
                    param ($version)
                    return Get-OrUpdateCache -cacheFileName "packages_links_for_xdebug_php_$($version)_xdebug" -compute {
                        return Show-SpinnerWhileJob -argumentList @($version) -scriptBlock {
                            param ($version)
                            $data = Get-XDebugFromUrl -url $Global:PVMConfig.links.xdebugHistorical -version $version
                            return @{ pvmData = $data }
                        } -rethrow $true
                    }
                }
                Download = {
                    param ($chosenItem, $phpPath, $skipConfirmation)

                    $temporaryDirectory = $null
                    try {
                        $result = Test-DownloadPrerequisites -url $chosenItem.href -minimumFreeSpaceMB $Global:PVMConfig.env.MIN_EXTENSION_INSTALL_FREE_SPACE_MB
                        if (-not $result -or -not $result.temporaryDirectory) {
                            Write-Color -message "`n$($result.message)" -foreColor $result.color
                            return $null
                        }

                        Show-Info -message "`nDownloading extension XDebug ($($result.sizeMB) MB)..."

                        $temporaryDirectory = $result.temporaryDirectory
                        $downloadPath = Get-RemoteFile -url $chosenItem.href -destinationPath "$temporaryDirectory\$($chosenItem.fileName)"
                        if (-not $downloadPath) {
                            Show-Error -message "`nFailed to download extension XDebug"
                            return $null
                        }

                        $extFile = @{
                            Name = $chosenItem.fileName
                            FullName = $downloadPath
                        }

                        $existingFile = $null
                        if (-not $skipConfirmation) {
                            $extIdName = ConvertTo-ExtensionId -name $extFile.Name
                            $existingFile = Get-ChildItemWrapper -path "$phpPath\ext" -Filter "*$extIdName*"
                            if ($existingFile) {
                                $response = Read-HostLabelled -prompt "$($extFile.Name) already exists. Would you like to overwrite it? (y/n)" -label 'Question' -notifyUser
                                if (Test-NoResponse -response $response) {
                                    $null = Remove-ItemWrapper -path $extFile.FullName
                                    Write-Gray -message "`nInstallation cancelled"
                                    return $null
                                }
                            }
                        }

                        if ($existingFile) {
                            $null = Remove-ItemWrapper -path $existingFile
                        }
                        $code = Move-ItemWrapper -path $extFile.FullName -destination "$phpPath\ext"
                        if ($code -ne 0) {
                            Show-Error -message "`nFailed to move '$($extFile.FullName)' to '$phpPath\ext'"
                            return $null
                        }

                        return $extFile
                    } catch {
                        $null = Add-LogEntry -data @{ header = 'Xdebug.org Handler - Failed to download extension'; exception = $_ }
                        return $null
                    } finally {
                        if ($temporaryDirectory) {
                            $null = Remove-ItemWrapper -path $temporaryDirectory
                        }
                    }
                }
                MoreInfoUrl = $Global:PVMConfig.links.xdebugHistorical
            }
            'pecl.php.net' = @{
                SupportedExtensions = @('*')
                ResolveLinks = {
                    param ($extName)

                    $currentVersionObj = Get-CurrentPHPVersion
                    $currentVersion = $currentVersionObj.version -replace '^(\d+\.\d+)\..*$', '$1'

                    return (Get-ExtensionPackages -extName $extName -version $currentVersion)
                }
                GetPackages = {
                    param ($version, $linksObj)
                    if (($null -eq $linksObj.links) -or ($linksObj.links.Count -eq 0)) {
                        return $null
                    }
                    return Get-OrUpdateCache -cacheFileName "packages_links_for_$($linksObj.extName)_php_$($version)_pecl" -compute {
                        return Show-SpinnerWhileJob -argumentList @($linksObj, $version) -scriptBlock {
                            param ($linksObj, $version)
                            $data = Get-PackagesFromSourceLinks -extName $linksObj.extName -version $version -links $linksObj.links
                            return @{ pvmData = $data }
                        } -rethrow $true
                    }
                }
                Download = {
                    param ($chosenItem, $phpPath, $skipConfirmation, $extName)

                    $temporaryDirectory = $null
                    try {
                        $result = Test-DownloadPrerequisites -url $chosenItem.href -minimumFreeSpaceMB $Global:PVMConfig.env.MIN_EXTENSION_INSTALL_FREE_SPACE_MB
                        if (-not $result -or -not $result.temporaryDirectory) {
                            Write-Color -message "`n$($result.message)" -foreColor $result.color
                            return $null
                        }

                        Show-Info -message "`nDownloading extension $extName ($($result.sizeMB) MB)..."

                        $temporaryDirectory = $result.temporaryDirectory
                        $downloadPath = Get-RemoteFile -url $chosenItem.href -destinationPath "$temporaryDirectory\$($chosenItem.fileName)"
                        if (-not $downloadPath) {
                            Show-Error -message "`nFailed to download extension $extName"
                            return $null
                        }

                        $fileNamePath = $chosenItem.fileName -replace '.zip$', ''
                        $extractPath = "$temporaryDirectory\$fileNamePath"
                        $code = Expand-Zip -zipPath "$extractPath.zip" -extractPath $extractPath -deleteZipAfter $true

                        if ($code -ne 0) {
                            Show-Error -message "`nFailed to extract extension $extName"
                            $null = Remove-ItemWrapper -path $extractPath
                            return $null
                        }

                        $files = Get-ChildItemWrapper -path $extractPath
                        $extFile = $files | Where-Object -FilterScript {
                            ($_.Name -match "^php_$extName.*\.dll$")
                        }

                        if (-not $extFile) {
                            $null = Remove-ItemWrapper -path $extractPath
                            return $null
                        }

                        $existingFile = $null
                        if (-not $skipConfirmation) {
                            $extIdName = ConvertTo-ExtensionId -name $extFile.Name
                            $existingFile = Get-ChildItemWrapper -path "$phpPath\ext" -Filter "*$extIdName*"
                            if ($existingFile) {
                                $response = Read-HostLabelled -prompt "$($extFile.Name) already exists. Would you like to overwrite it? (y/n)" -label 'Question' -notifyUser
                                if (Test-NoResponse -response $response) {
                                    $null = Remove-ItemWrapper -path $extractPath
                                    Write-Gray -message "`nInstallation cancelled"
                                    return $null
                                }
                            }
                        }

                        if ($existingFile) {
                            $null = Remove-ItemWrapper -path $existingFile
                        }
                        $code = Move-ItemWrapper -path $extFile.FullName -destination "$phpPath\ext"
                        $null = Remove-ItemWrapper -path $extractPath
                        if ($code -ne 0) {
                            Show-Error -message "`nFailed to move '$($extFile.FullName)' to '$phpPath\ext'"
                            return $null
                        }

                        return $extFile
                    } catch {
                        $null = Add-LogEntry -data @{ header = 'PECL Handler - Failed to download extension'; exception = $_ }
                        return $null
                    } finally {
                        if ($temporaryDirectory) {
                            $null = Remove-ItemWrapper -path $temporaryDirectory
                        }
                    }
                }
                MoreInfoUrl = {
                    param ($extName)
                    return "$($Global:PVMConfig.links.peclPackageRoot)/$extName"
                }
            }
        }
        ExtensionConfigHandlers = @{
            'xdebug' = {
                param ($iniPath, $fileName, $extVersion)

                try {
                    $null = Backup-IniFile -iniPath $iniPath

                    # Remove existing xdebug config using the config functions
                    $xdebugV2Config = Get-XdebugConfigV2 -dllPath $fileName
                    $xdebugV3Config = Get-XdebugConfigV3 -dllPath $fileName

                    # Build patterns from the actual config functions
                    $xdebugPatterns = @(
                        '^\[xdebug\]',
                        '^;?zend_extension=.*xdebug'
                    )

                    $lines = Get-ContentWrapper -path $iniPath
                    # Add patterns from v2 config
                    foreach ($line in $xdebugV2Config) {
                        if ($line -match '^xdebug\.\w+') {
                            $key = $line -replace '^xdebug\.(\w+)=.*$', '$1'
                            $xdebugPatterns += "^xdebug\.$key"
                        }
                    }

                    # Add patterns from v3 config
                    foreach ($line in $xdebugV3Config) {
                        if ($line -match '^xdebug\.\w+') {
                            $key = $line -replace '^xdebug\.(\w+)=.*$', '$1'
                            $xdebugPatterns += "^xdebug\.$key"
                        }
                    }

                    $newLines = @()
                    foreach ($line in $lines) {
                        $isXdebugLine = $false
                        foreach ($pattern in $xdebugPatterns) {
                            if ($line -match $pattern) {
                                $isXdebugLine = $true
                                break
                            }
                        }
                        if (-not $isXdebugLine) {
                            $newLines += $line
                        }
                    }

                    $code = Set-ContentWrapper -path $iniPath -value $newLines
                    if ($code -ne 0) {
                        Show-Error -message "`nFailed to write to '$iniPath'"
                        return -1
                    }

                    # Add new xdebug config
                    $xDebugConfig = Get-XdebugConfigV2 -dllPath $fileName
                    if ($extVersion -like '3.*') {
                        $xDebugConfig = Get-XdebugConfigV3 -dllPath $fileName
                    }
                    $xDebugConfig = "`n$($xDebugConfig -join "`n")"

                    $code = Add-ContentWrapper -path $iniPath -value $xDebugConfig
                    if ($code -ne 0) {
                        Show-Error -message "`nFailed to add 'XDebug' to ini file!"
                        return -1
                    }

                    Show-Success -message "`n'XDebug' added to ini file successfully."
                    return 0
                } catch {
                    $null = Add-LogEntry -data @{ header = 'Xdebug Config Handler - Failed to apply configuration'; exception = $_ }
                    return -1
                }
            }
            'apcu' = {
                param ($iniPath, $fileName, $extVersion)

                try {
                    $null = Backup-IniFile -iniPath $iniPath

                    # Remove existing apcu config
                    $apcuPatterns = @(
                        '^\s*;?\s*\[apcu\]',
                        '^\s*;?\s*extension\s*=\s*.*apcu',
                        '^\s*;?\s*apc\.enabled\s*=',
                        '^\s*;?\s*apc\.enable_cli\s*='
                    )

                    $lines = Get-ContentWrapper -path $iniPath
                    $newLines = @()
                    foreach ($line in $lines) {
                        $isApcuLine = $false
                        foreach ($pattern in $apcuPatterns) {
                            if ($line -match $pattern) {
                                $isApcuLine = $true
                                break
                            }
                        }
                        if (-not $isApcuLine) {
                            $newLines += $line
                        }
                    }

                    $code = Set-ContentWrapper -path $iniPath -value $newLines
                    if ($code -ne 0) {
                        Show-Error -message "`nFailed to write to '$iniPath'"
                        return -1
                    }

                    # Add new apcu config
                    $apcuConfig = @(
                        '[apcu]',
                        ";extension=$fileName",
                        'apc.enabled=1',
                        'apc.enable_cli=1'
                    )
                    $apcuConfig = "`n$($apcuConfig -join "`n")"

                    $code = Add-ContentWrapper -path $iniPath -value $apcuConfig
                    if ($code -ne 0) {
                        Show-Error -message "`nFailed to add 'APCu' to ini file!"
                        return -1
                    }

                    Show-Success -message "`n'APCu' added to ini file successfully."
                    return 0
                } catch {
                    $null = Add-LogEntry -data @{ header = 'APCu Config Handler - Failed to apply configuration'; exception = $_ }
                    return -1
                }
            }
            'default' = {
                param ($iniPath, $fileName, $extVersion)

                return (Add-MissingPHPExtensionToIni -iniPath $iniPath -extFileName $fileName -enable $false)
            }
        }
    }
}

function Get-SourceHandler {
    param ($sourceUrl)

    $handlers = Get-ExtensionHandlers
    $sourceHandlers = $handlers.SourceHandlers

    if ($sourceHandlers.ContainsKey($sourceUrl)) {
        return $sourceHandlers[$sourceUrl]
    }

    # Default to PECL handler for unknown sources
    return $sourceHandlers['pecl.php.net']
}

function Get-ExtensionConfigHandler {
    param ($extName)

    $handlers = Get-ExtensionHandlers
    $configHandlers = $handlers.ExtensionConfigHandlers

    $baseExtName = ConvertTo-ExtensionId -name $extName

    if ($configHandlers.ContainsKey($baseExtName)) {
        return $configHandlers[$baseExtName]
    }

    # Default handler - no special configuration needed
    return $configHandlers['default']
}

function Get-XDebugFromUrl {
    param ($url, $version)

    try {
        $html = Invoke-WebRequestWrapper -uri $url
        $links = $html.Links

        $formattedList = @()
        $links | ForEach-Object -Process {
            if (-not $_.href) { return }

            $fileName = [System.IO.Path]::GetFileName($_.href)

            if ($fileName -notmatch '^php_xdebug-.*\.dll$') { return }

            if ($fileName -notmatch "php_xdebug-[\d\.a-zA-Z]+-$version-") { return }

            $xDebugVersion = '2.0'
            if ($fileName -match 'php_xdebug-([^-]+)') {
                $xDebugVersion = $matches[1]
            }

            $formattedList += @{
                href          = "$($Global:PVMConfig.links.xdebugBase)$($_.href)"
                version       = $version
                extVersion    = $xDebugVersion;
                arch          = if ($fileName -match '(x86_64|x64)(?=\.dll$)') { 'x64' } else { 'x86' }
                buildType     = if ($fileName -match '(?i)(?:^|-)nts(?:-|\.dll$)') { 'NTS' } else { 'TS' }
                compiler      = if ($fileName -match '(?i)\b(vs|vc)\d+\b') { $matches[0].ToUpper() } else { 'unknown' }
                fileName      = $fileName
            }
        }

        return $formattedList
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to fetch xdebug versions from $url"; exception = $_ }
        return @()
    }
}

function Get-XdebugConfigV2 {
    param ($dllPath)

    return @(
        '[xdebug]'
        ";zend_extension='$dllPath'"
        'xdebug.remote_enable=1'
        'xdebug.remote_host=127.0.0.1'
        'xdebug.remote_port=9000'
    )
}

function Get-XdebugConfigV3 {
    param ($dllPath)

    return @(
        '[xdebug]'
        ";zend_extension='$dllPath'"
        'xdebug.mode=debug'
        'xdebug.client_host=127.0.0.1'
        'xdebug.client_port=9003'
    )
}

function Get-ExtensionCategoriesByPage {
    param ($extCategory, $link, $page = 1)

    $availableExtensions = [System.Collections.Generic.List[object]]::new()
    $subCategories = [System.Collections.Generic.List[object]]::new()
    $hasMore = $false
    try {
        $html = Invoke-WebRequestWrapper -uri "$($Global:PVMConfig.links.peclBase)/$($link.TrimStart('/'))&pageID=$page"
        $html.Links | ForEach-Object -Process {
            if (-not $_.href) { return }

            # sub category found
            if ($_.href -match '^/packages\.php\?catpid=\d+&amp;catname=([A-Za-z+]+)$') {
                $subCategoryName = [System.Net.WebUtility]::HtmlDecode($matches[1]) -replace '\+', ' '
                if ($subCategoryName -ne $extCategory) {
                    $subCategories.Add($subCategoryName)
                }
            }

            if ($_.href -match '^/packages\.php\?catpid=\d+&amp;catname=[A-Za-z+]+&pageID=(\d+)$') {
                $hasMore = ($page -eq ($matches[1] - 1))
                return
            }
            if ($_.href -notmatch '^/package/[A-Za-z0-9_]+$') {
                return
            }

            $null = $_.outerHTML -match '(?s)<strong>(?<package>.*?)</strong>.*?<td[^>]*>(?<description>.*?)</td>'
            $description = $matches['description']

            $availableExtensions.Add(@{
                extName     = ($_.href -replace '/package/', '').Trim()
                description = $description
                href        = "$($Global:PVMConfig.links.peclBase)$($_.href)"
                extCategory = $extCategory
                source      = (Get-BaseUrl -url $Global:PVMConfig.links.peclBase)
            })
        }
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to fetch extensions for category: '$extCategory' / page: $page'"; exception = $_ }
    }

    return @{
        hasMore             = $hasMore
        availableExtensions = $availableExtensions
        subCategories       = $subCategories
    }
}

function Get-PHPExtensionsFromSource {
    $availableExtensions = @{}
    try {
        $html_cat = Invoke-WebRequestWrapper -uri $Global:PVMConfig.links.peclPackages
        $null = $html_cat.Links | Where-Object -FilterScript {
            if (-not $_.href) { return $false }

            $href = $_.href
            if ($href -notmatch '^/packages\.php\?catpid=\d+&amp;catname=([A-Za-z+]+)$') {
                return $false
            }

            $extCategory = $matches[1] -replace '\+', ' '

            $availableExtensions = Show-SpinnerWhileJob -argumentList @($availableExtensions, $extCategory, $href) -scriptBlock {
                param ($availableExtensions, $extCategory, $href)

                $currentCategoryResult = [System.Collections.Generic.List[object]]::new()
                $subCategories = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                $page = 1
                do {
                    $hasMore = $false
                    $result = Get-ExtensionCategoriesByPage -extCategory $extCategory -link $href -page $page
                    $currentCategoryResult.AddRange($result.availableExtensions)
                    if ($result.subCategories) {
                        $result.subCategories | ForEach-Object -Process {
                            $null = $subCategories.Add($_)
                        }
                    }
                    $hasMore = $result.hasMore
                    $page++
                } while ($hasMore)

                if ($currentCategoryResult.Count -gt 0 -or $subCategories.Count -gt 0) {
                    if ($availableExtensions.ContainsKey($extCategory)) {
                        $existingSubCategories = @($availableExtensions[$extCategory].subCategories)
                        $newSubCategories = @($subCategories | Where-Object -FilterScript {
                            $subCategory = $_
                            -not ($existingSubCategories | Where-Object -FilterScript { $_ -eq $subCategory })
                        })
                        $availableExtensions[$extCategory].subCategories += $newSubCategories

                        $existingExtensions = @($availableExtensions[$extCategory].extensions)
                        $newExtensions = @($currentCategoryResult | Where-Object -FilterScript {
                            $extension = $_
                            -not ($existingExtensions | Where-Object -FilterScript {
                                ($_.href -and $_.href -eq $extension.href) -or
                                (-not $_.href -and $_.extName -eq $extension.extName)
                            })
                        })
                        $availableExtensions[$extCategory].extensions += $newExtensions
                    } else {
                        $availableExtensions[$extCategory] = [pscustomobject] @{
                            parentCategory = $null
                            extensions     = @($currentCategoryResult)
                            subCategories  = @($subCategories)
                        }
                    }
                }

                return @{ pvmData = $availableExtensions }
            } -message @{ content = "  Loading category '$extCategory'..."; color = 'Cyan' } -rethrow $true

            return $true
        }

        $availableExtensions.Keys | ForEach-Object -Process {
            $parentCategory = $_
            $parentData = $availableExtensions[$parentCategory]
            if (-not ($parentData.PSObject.Properties.Name -contains 'subCategories')) {
                return
            }

            $parentData.subCategories | ForEach-Object -Process {
                $subCategory = $_
                if (-not $availableExtensions.ContainsKey($subCategory)) {
                    return
                }

                $childData = $availableExtensions[$subCategory]
                if ($null -eq $childData.parentCategory) {
                    $childData.parentCategory = $parentCategory
                }

                $childNames = @($childData.extensions | ForEach-Object -Process { $_.extName })
                $parentData.extensions = @($parentData.extensions | Where-Object -FilterScript { $_.extName -notin $childNames })
            }
        }

        $availableExtensions['XDebug'] = [pscustomobject] @{
            parentCategory = $null
            subCategories = @()
            extensions  = @(
                @{
                    href        = $Global:PVMConfig.links.xdebugHistorical
                    extName     = 'xdebug'
                    extCategory = 'XDebug'
                    description = 'Xdebug is a debugging and productivity extension for PHP'
                    source      = (Get-BaseUrl -url $Global:PVMConfig.links.xdebugBase)
                }
            )
        }
        $availableExtensionsOrdered = [ordered] @{}
        $availableExtensions.GetEnumerator() | Sort-Object -Property Key | ForEach-Object -Process { $availableExtensionsOrdered[$_.Key] = $_.Value }

        return $availableExtensionsOrdered
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to get PHP extensions from source"; exception = $_ }
        return @{}
    }
}

function Get-AvailablePHPExtensions {
    return Get-OrUpdateCache -cacheFileName 'available_extensions' -compute {
        return [pscustomobject] (Get-PHPExtensionsFromSource)
    }
}

function Get-FilteredPHPExtensionsByCategory {
    param ($availableExtensions, $term = $null)

    $allExtensions = @{}
    $foundExtensions = @{}
    $totalExtensionsCount = 0
    $totalSearchedExtensions = 0

    foreach ($category in $availableExtensions.PSObject.Properties) {
        $categoryExtensions = if ($category.Value.PSObject.Properties.Name -contains 'extensions') {
            $category.Value.extensions
        } else {
            $category.Value
        }
        $categoryExtensions = @($categoryExtensions)

        $allExtensions[$category.Name] = $categoryExtensions
        $totalExtensionsCount += $categoryExtensions.Count

        $categoryMatches = $category.Name -like "*$term*"
        if ($term -and -not $categoryMatches) {
            $searchResult = $categoryExtensions | Where-Object -FilterScript {
                return ($_.extName -like "*$term*" -or $_.description -like "*$term*")
            }
        } else {
            $searchResult = $categoryExtensions
        }
        $searchResult = @($searchResult)
        if ($searchResult.Length -gt 0) {
            $foundExtensions[$category.Name] = $searchResult
            $totalSearchedExtensions += $searchResult.Count
        }
    }

    return @{
        availableExtensions     = $allExtensions
        totalCategoriesCount    = $allExtensions.Count
        totalExtensionsCount    = $totalExtensionsCount
        searchResults           = $foundExtensions
        totalSearchedCategories = $foundExtensions.Count
        totalSearchedExtensions = $totalSearchedExtensions
    }
}

function Get-ExtensionAvailableReleasesLinks {
    param ($extName)

    $links = [System.Collections.Generic.List[object]]::new()

    try {
        $html = Invoke-WebRequestWrapper -uri "$($Global:PVMConfig.links.peclPackageRoot)/$extName"
        $null = $html.Links | Foreach-Object -Process {
            if ($_.href -match "/package/$extName/([^/]+)/windows$") {
                $links.Add(@{ href = "$($Global:PVMConfig.links.peclBase)$($_.href)" })
            }
        }
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to fetch links for extension: '$extName'"; exception = $_ }
    }

    return $links
}

function Get-PackagesFromSourceLinks {
    param ($extName, $version, $links)

    $formattedList = [System.Collections.Generic.List[object]]::new()
    $links | ForEach-Object -Process {
        try {
            $extVersion = $_.href -replace "$($Global:PVMConfig.links.peclBase)/package/$extName/", '' -replace '/windows', ''
            $html = Invoke-WebRequestWrapper -uri "$($Global:PVMConfig.links.peclPackageRoot)/$extName/$extVersion/windows"
            $html.Links | ForEach-Object -Process {
                if (-not $_.href) { return }

                $fileName = [System.IO.Path]::GetFileName($_.href)

                if ($fileName -notmatch "^php_$extName-.*\.zip$") { return }

                # if ($fileName -notmatch "php_$extName-$version-") { return }
                if ($fileName -notmatch "^php_$extName-[\d\.]+(?:[a-z]+\d+)?-$version-") { return }

                $formattedList.Add(@{
                    href       = $_.href
                    version    = $version
                    extVersion = $extVersion
                    arch       = if ($fileName -match '(x86_64|x64)(?=\.zip$)') { 'x64' } else { 'x86' }
                    buildType  = if ($fileName -match '(?i)(?:^|-)nts(?:-|\.zip$)') { 'NTS' } else { 'TS' }
                    compiler   = if ($fileName -match '(?i)\b(vs|vc)\d+\b') { $matches[0].ToUpper() } else { 'unknown' }
                    fileName   = $fileName
                })
            }
        } catch {
            $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to find packages for $extName v$extVersion"; exception = $_ }
        }
    }

    return $formattedList
}

function Get-ExtensionMatchingCategories {
    param ($extName)

    $availableExtensions = Get-AvailablePHPExtensions

    if ($availableExtensions.Count -eq 0) {
        Show-Error -message "`nNo extensions found"
        return @()
    }

    $grouped = Get-FilteredPHPExtensionsByCategory -availableExtensions $availableExtensions -term $extName
    $linksMatchingExtName = $grouped.searchResults.Values | ForEach-Object -Process { $_ }

    return $linksMatchingExtName
}

function Select-ExtensionFromMatches {
    param ($linksMatchingExtName)

    if ($null -eq $linksMatchingExtName -or $linksMatchingExtName.Length -eq 0) {
        return $null
    }

    if ($linksMatchingExtName.Length -eq 1) {
        $chosenItem = $($linksMatchingExtName)
        $extName = $chosenItem.extName
        Show-Message -message "`nMatching found : '$extName'"
        return $chosenItem
    }

    Write-Cyan -message "`nMatching '$extName' extension:" -underlined
    $index = 0

    $sorted = $linksMatchingExtName | Sort-Object -Property @{ Expression = { $_.source } }, @{ Expression = { $_.extName } }, @{ Expression = { $_.extCategory } }

    $maxNameLength = ($sorted.extName | Measure-Object -Maximum Length).Maximum + ($Global:PVMConfig.env.MIN_PAD_RIGHT_LENGTH * 2)
    $sorted | ForEach-Object -Process {
        $extItem = "$($_.extName) ".PadRight($maxNameLength, '.')
        $source = $_.source
        Show-Message -message "[$index] $extItem $source"
        $index++
    }

    do {
        $choiceRaw = Read-HostLabelled -prompt 'Enter the [number] of your selection' -label 'Options' -notifyUser
        if ([string]::IsNullOrWhiteSpace($choiceRaw)) {
            Write-Gray -message "`nOperation cancelled"
            return $null
        }

        $choice = $null
        if (-not [int]::TryParse($choiceRaw, [ref]$choice)) {
            Show-Warning -message "`nPlease enter a valid positive number."
            continue
        }

        if ($choice -lt 0 -or $choice -gt $linksMatchingExtName.Length - 1) {
            Show-Warning -message "`nNumber must be between 0 and $($linksMatchingExtName.Length - 1)."
            continue
        }

        return $sorted[$choice]
    } while ($true)
}

function Resolve-ExtensionLinks {
    param ($extName, $version)

    try {
        $links = Get-OrUpdateCache -cacheFileName "available_$($extName)_versions_$($version)_pecl" -compute {
            return Get-ExtensionAvailableReleasesLinks -extName $extName
        }

        if ($links -and $links.Count -gt 0) {
            return @{
                extName = $extName
                links   = $links
                source  = 'pecl.php.net'
            }
        }

        Show-Message -message "`nDirect link for extension '$extName' not found, Loading matching extensions..."

        $linksMatchingExtName = Get-ExtensionMatchingCategories -extName $extName

        if ($linksMatchingExtName.Length -eq 0) {
            Show-Error -message "`nExtension '$extName' not found"
            return $null
        }

        $chosenItem = Select-ExtensionFromMatches -linksMatchingExtName $linksMatchingExtName

        if (-not $chosenItem) { return $null }

        $extName = $chosenItem.extName
        $source = $chosenItem.source
        Show-Message -message "`nLoading links for '$extName'..."

        # Only get PECL links if the source is pecl.php.net
        if ($source -eq 'pecl.php.net') {
            $links = Get-OrUpdateCache -cacheFileName "available_$($extName)_versions_$($version)_pecl" -compute {
                return Get-ExtensionAvailableReleasesLinks -extName $extName
            }
        } else {
            $links = @()
        }

        return @{
            extName = $extName
            links   = $links
            source  = $source
        }
    } catch {
        $null = Add-LogEntry -data @{ header = "$($MyInvocation.MyCommand.Name) - Failed to resolve links for extension: '$extName'"; exception = $_ }
        return $null
    }
}

function Get-ExtensionPackages {
    param ($extName, $version)

    $linksObj = Resolve-ExtensionLinks -extName $extName -version $version

    if ($null -eq $linksObj) {
        return @{ extName = $extName; data = $null; source = 'unknown' }
    }

    $handler = Get-SourceHandler -sourceUrl $linksObj.source
    if (-not $handler) {
        return @{ extName = $linksObj.extName; data = $null; source = $linksObj.source }
    }

    $formattedList = if ($linksObj.source -eq 'pecl.php.net') {
        & $handler.GetPackages -version $version -linksObj $linksObj
    } else {
        & $handler.GetPackages -version $version
    }

    if ($null -eq $formattedList) {
        return @{ extName = $linksObj.extName; data = $null; source = $linksObj.source }
    }

    return @{
        extName = $linksObj.extName
        data    = $formattedList
        source  = $linksObj.source
    }
}
