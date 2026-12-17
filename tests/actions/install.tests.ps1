
BeforeAll {
    if (-not $Global:CurrentTestDrive) {
        $currentFileName = Split-Path -Path $PSCommandPath -Leaf
        $msg = "`nTest Drive is not set for '$currentFileName'"
        $line = "`n$('=' * $msg.Length)"
        $errorMessage = $line + $msg + $line
        throw " `n$errorMessage"
    }

    $script:TEST_DRIVE = $Global:CurrentTestDrive

    $script:PHP_DIR = $Global:PVMConfig.paths.directories.php
    $script:PHP_WIN_ARCHIVES_URL = $Global:PVMConfig.links.phpWinArchives
    $script:PHP_WIN_RELEASES_URL = $Global:PVMConfig.links.phpWinReleases

    # Mock registry for testing environment variables
    $script:MockRegistry = @{
        Machine = @{
            'Path' = 'C:\Windows\System32;C:\Program Files\Git\bin'
        }
    }

    $script:MockRegistryThrowException = $false
    $script:MockRegistryException = 'Registry access denied'

    # Mock file system
    $script:MockFileSystem = @{
        Directories = @()
        Files = @{}
        WebResponses = @{}
        DownloadFails = $false
    }

    function Reset-MockState {
        $script:MockRegistryThrowException = $false
        $script:MockFileSystem.DownloadFails = $false
        $script:MockFileSystem.WebResponses = @{}
        $script:MockFileSystem.Files = @{}
        $script:MockFileSystem.Directories = @()
        $script:MockRegistry = @{
            Machine = @{
                'Path' = 'C:\Windows\System32;C:\Program Files\Git\bin'
            }
        }
    }

    function Set-MockWebResponse {
        param ($url, $content, $links = @())
        $script:MockFileSystem.WebResponses[$url] = @{
            Content = $content
            Links = $links
        }
    }

    Mock Add-LogEntry { return 0 }

    Mock Invoke-WebRequestWrapper {
        param ($uri, $outFile = $null)

        if ($script:MockFileSystem.DownloadFails) {
            throw 'Network error'
        }

        if ($script:MockFileSystem.WebResponses.ContainsKey($uri)) {
            $response = $script:MockFileSystem.WebResponses[$uri]
            if ($outFile) {
                $script:MockFileSystem.Files[$outFile] = 'Downloaded content'
                return
            }
            return @{
                Content = $response.Content
                Links = $response.Links
            }
        }

        throw "URL not mocked: $uri"
    }

    Mock Test-FileExists {
        param ($path)

        return $script:MockFileSystem.Files.ContainsKey($path)
    }

    Mock Test-DirectoryExists {
        param ($path)

        return $script:MockFileSystem.Directories -contains $path
    }

    Mock Read-HostLabelled {
        param ($prompt)
        return $script:MockUserInput
    }

    Mock Show-Info { }
    Mock Show-Error { }
    Mock Show-Success { }
    Mock Show-Message { }
    Mock Show-Warning { }
    Mock Show-LabelledSuccess { }
    Mock Show-LabelledError { }
    Mock Write-Gray { }
    Mock Write-Color { }
}

Describe "Get-LatestPHPVersion" {
    BeforeEach {
        Reset-MockState
        Mock Save-CachedData { return 0 }
        Mock Show-SpinnerWhileJob {
            param ($scriptBlock, $message, $noClear, $argumentList, $rethrow)
            $result = & $scriptBlock @argumentList
            return $result.pvmData
        }
    }

    It "Should return the latest available version" {
        $mockLinks = @(
            @{ href = '/downloads/releases/php-8.0.10-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.1.12-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.2.1-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.1.15-nts-Win32-vs16-x64.zip' }
        )

        Set-MockWebResponse -url $script:PHP_WIN_ARCHIVES_URL -links $mockLinks
        Set-MockWebResponse -url $script:PHP_WIN_RELEASES_URL -links $mockLinks

        $result = Get-LatestPHPVersion

        $result | Should -Not -BeNullOrEmpty
        $result.version | Should -Be '8.2.1'
        $result.arch | Should -Be 'x64'
        $result.buildType | Should -Be 'TS'
    }

    It "Should filter by valid url" {
        $mockLinks = @(
            @{ href = $null },
            @{ href = '/downloads/releases/php-8.3.32-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-debug-pack-8.3.32-Win32-vs16-x64.zip' }
            @{ href = '/downloads/releases/php-devel-pack-8.3.32-Win32-vs16-x64.zip' }
            @{ href = '/downloads/releases/php-test-pack-8.3.32.zip' }
        )

        Set-MockWebResponse -url $script:PHP_WIN_ARCHIVES_URL -links $mockLinks
        Set-MockWebResponse -url $script:PHP_WIN_RELEASES_URL -links $mockLinks

        $result = Get-LatestPHPVersion

        $result | Should -Not -BeNullOrEmpty
        $result.version | Should -Be '8.3.32'
        $result.arch | Should -Be 'x64'
        $result.buildType | Should -Be 'ts'
    }

    It "Should filter by architecture and build type" {
        $mockLinks = @(
            @{ href = '/downloads/releases/php-8.3.0-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.3.1-nts-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.3.2-Win32-vs16-x86.zip' },
            @{ href = '/downloads/releases/php-8.3.3-nts-Win32-vs16-x86.zip' }
        )

        Set-MockWebResponse -url $script:PHP_WIN_ARCHIVES_URL -links $mockLinks
        Set-MockWebResponse -url $script:PHP_WIN_RELEASES_URL -links $mockLinks

        $result = Get-LatestPHPVersion -arch 'x86' -buildType 'nts'

        $result | Should -Not -BeNullOrEmpty
        $result.version | Should -Be '8.3.3'
        $result.arch | Should -Be 'x86'
        $result.buildType | Should -Be 'nts'
    }

    It "Should return null when no versions are available" {
        Set-MockWebResponse -url $script:PHP_WIN_ARCHIVES_URL -links @()
        Set-MockWebResponse -url $script:PHP_WIN_RELEASES_URL -links @()

        $result = Get-LatestPHPVersion

        $result | Should -BeNullOrEmpty
    }

    It "Should handle exception gracefully" {
        Mock Get-SourceUrls { throw 'Error' }

        $result = Get-LatestPHPVersion

        $result | Should -BeNullOrEmpty
    }

    It "Should read from cache if available" {
        Mock Get-OrUpdateCache {
            return @(
                @{version = '5.6'; arch = 'x64'; buildType = 'nts'}
                @{version = '5.6'; arch = 'x86'; buildType = 'nts'}
                @{version = '7.4'; arch = 'x64'; buildType = 'nts'}
                @{version = '8.0'; arch = 'x64'; buildType = 'nts'}
                @{version = '8.0'; arch = 'x86'; buildType = 'nts'}
            )
        }

        $result = Get-LatestPHPVersion

        $result.version | Should -Be '8.0'
        $result.arch | Should -Be 'x64'
        $result.buildType | Should -Be 'nts'
    }

    It "Should read from source if cache is empty" {
        Mock Get-DataFromCache { return @() }

        $mockLinks = @(
            @{ href = '/downloads/releases/php-8.3.0-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.3.1-nts-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.3.2-Win32-vs16-x86.zip' },
            @{ href = '/downloads/releases/php-8.3.3-nts-Win32-vs16-x86.zip' }
        )

        Set-MockWebResponse -url $script:PHP_WIN_ARCHIVES_URL -links $mockLinks
        Set-MockWebResponse -url $script:PHP_WIN_RELEASES_URL -links $mockLinks

        $result = Get-LatestPHPVersion

        $result | Should -Not -BeNullOrEmpty
    }

    It "Should return empty array when exceptions occur" {
        Mock Get-OrUpdateCache { throw 'Test exception' }

        $result = Get-LatestPHPVersion

        $result | Should -BeNullOrEmpty
    }

    It "Should return empty array when exceptions occur in Invoke-WebRequestWrapper" {
        Mock Invoke-WebRequestWrapper { throw 'Test exception' }

        $result = Get-LatestPHPVersion

        $result | Should -BeNullOrEmpty
    }

    It "Should return empty array when exceptions occur in Get-LatestPHPVersionFromUrl" {
        Mock Get-LatestPHPVersionFromUrl { throw 'Test exception' }

        $result = Get-LatestPHPVersion

        $result | Should -BeNullOrEmpty
    }
}

Describe "Get-LatestPHPVersionFromUrl" {
    BeforeEach {
        Reset-MockState
    }

    It "Should parse PHP versions correctly" {
        $mockLinks = @(
            @{ href = $null },
            @{ href = '/downloads/releases/php-8.1.0-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.1.1-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-debug-pack-8.3.32-Win32-vs16-x64.zip' }
            @{ href = '/downloads/releases/php-devel-pack-8.3.32-Win32-vs16-x64.zip' }
            @{ href = '/downloads/releases/php-test-pack-8.3.32.zip' }
        )
        Set-MockWebResponse -url 'https://test.com' -links $mockLinks

        $result = Get-LatestPHPVersionFromUrl -url 'https://test.com'

        $result.Count | Should -Be 2
        $result[0].version | Should -Be '8.1.0'
        $result[1].version | Should -Be '8.1.1'
    }

    It "Should handle network errors gracefully" {
        $script:MockFileSystem.DownloadFails = $true

        $result = Get-LatestPHPVersionFromUrl -url 'https://test.com'

        $result | Should -Be @()
    }

    It "Should filter out debug and nts versions" {
        $mockLinks = @(
            @{ href = '/downloads/releases/php-8.1.0-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-debug-8.1.0-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-devel-8.1.0-Win32-vs16-x64.zip' },
            @{ href = '/downloads/releases/php-8.1.0-nts-Win32-vs16-x64.zip' }
        )
        Set-MockWebResponse -url 'https://test.com' -links $mockLinks

        $result = Get-LatestPHPVersionFromUrl -url 'https://test.com'

        $result.Length | Should -Be 2
        $result[0].version | Should -Be '8.1.0'
        $result[1].version | Should -Be '8.1.0'
    }
}

Describe "Get-PHPVersions" {
    BeforeEach {
        Reset-MockState
    }

    It "Should return empty hashtable when no versions found" {
        Mock Get-PHPListToInstall { return @{} }

        $result = Get-PHPVersions -version '8.1' -arch 'x64'

        $result | Should -BeOfType [hashtable]
        $result.Count | Should -Be 0
        Should -Invoke Show-Error -Times 1 -ParameterFilter {
            $message -like '*No PHP versions found in the source. Please check your internet connection or the source URLs.*'
        }
    }

    It "Should return empty hashtable when no archives or releases found" {
        Mock Get-PHPListToInstall { return @{ 'Archives' = @(); 'Releases' = @() } }

        $result = Get-PHPVersions -version '8.1' -arch 'x64'

        $result | Should -BeOfType [hashtable]
        $result.Count | Should -Be 0
        Should -Invoke Show-Error -Exactly 1 -ParameterFilter {
            $message -like '*No PHP versions found in the source. Please check your internet connection or the source URLs*'
        }
    }

    It "Should return versions for x64 architecture" {
        Mock Get-PHPListToInstall {
            return [PSCustomObject]@{
                Archives = @(
                    [PSCustomObject]@{ version = '8.1.0'; arch = 'x64'; buildType = 'TS'; link = '/downloads/releases/php-8.1.0-Win32-vs16-x64.zip' }
                    [PSCustomObject]@{ version = '8.1.0'; arch = 'x86'; buildType = 'TS'; link = '/downloads/releases/php-8.1.0-Win32-vs16-x86.zip' }
                )
                Releases = @()
            }
        }

        $result = Get-PHPVersions -version '8.1' -arch 'x64'

        $result.Count | Should -BeGreaterThan 0
        $result.Archives.Count | Should -BeGreaterThan 0
        $result.Archives[0].arch | Should -Be 'x64'
    }

    It "Should return versions for NTS Build type" {
        Mock Get-PHPListToInstall {
            return [PSCustomObject]@{
                Archives = @(
                    [PSCustomObject]@{ version = '8.1.0'; arch = 'x64'; buildType = 'NTS'; link = '/downloads/releases/php-8.1.0-nts-Win32-vs16-x64.zip' }
                    [PSCustomObject]@{ version = '8.1.0'; arch = 'x64'; buildType = 'TS'; link = '/downloads/releases/php-8.1.0-Win32-vs16-x64.zip' }
                )
                Releases = @()
            }
        }

        $result = Get-PHPVersions -version '8.1' -buildType 'NTS'

        $result.Count | Should -BeGreaterThan 0
        $result.Archives.Count | Should -BeGreaterThan 0
        $result.Archives[0].buildType | Should -Be 'NTS'
    }

    It "Should handle exception gracefully" {
        Mock Get-PHPListToInstall { throw 'Error' }

        $result = Get-PHPVersions -version '8.1'

        $result | Should -BeOfType [hashtable]
        $result.Count | Should -Be 0
    }

    It "Should return empty when no matching versions found" {
        Mock Get-PHPListToInstall {
            return [PSCustomObject]@{
                Archives = @(
                    [PSCustomObject]@{ version = '8.2.0'; arch = 'x64'; buildType = 'TS'; link = '/downloads/releases/php-8.2.0-Win32-vs16-x64.zip' }
                )
                Releases = @()
            }
        }

        $result = Get-PHPVersions -version '8.1'

        $result.Count | Should -Be 0
    }

    It "Should filter by version prefix" {
        Mock Get-PHPListToInstall {
            return [PSCustomObject]@{
                Archives = @(
                    [PSCustomObject]@{ version = '8.1.0'; arch = 'x64'; buildType = 'TS'; link = '/downloads/releases/php-8.1.0-Win32-vs16-x64.zip' }
                    [PSCustomObject]@{ version = '8.1.1'; arch = 'x64'; buildType = 'TS'; link = '/downloads/releases/php-8.1.1-Win32-vs16-x64.zip' }
                    [PSCustomObject]@{ version = '8.2.0'; arch = 'x64'; buildType = 'TS'; link = '/downloads/releases/php-8.2.0-Win32-vs16-x64.zip' }
                )
                Releases = @()
            }
        }

        $result = Get-PHPVersions -version '8.1'

        $result.Count | Should -BeGreaterThan 0
        $result.Archives.Count | Should -Be 2
    }
}

Describe "Get-PHP" {
    BeforeAll {
        Mock New-Directory { return 0 }
    }

    BeforeEach {
        Mock Show-SpinnerWhileJob {
            param ($scriptBlock, $message, $noClear, $argumentList, $rethrow)
            $result = & $scriptBlock @argumentList
            return $result.pvmData
        }
    }

    It "Should download PHP successfully" {
        $tempDirectory = "$script:TEST_DRIVE\temp\php"
        $fileName = 'php-8.1.0-Win32-vs16-x64.zip'
        Mock Test-DownloadPrerequisites { return @{ temporaryDirectory = $tempDirectory; sizeMB = 10 } }
        Mock Get-RemoteFile { return "$tempDirectory\$fileName" }
        Mock Get-SHA256HashesFromRemote { return @{} }
        Mock Get-SHA256HashFromFile { return 'a1b2c3d4e5f67890abcdef1234567890abcdef1234567890abcdef1234567890' }
        Mock Test-SHA256HashValid { return $true }

        $result = Get-PHP -versionObject @{ fileName = $fileName; version = '8.1.0' }

        $result.downloadPath | Should -Be "$tempDirectory\$fileName"
        $result.temporaryDirectory | Should -Be $tempDirectory
        $result.success | Should -BeTrue
    }

    It "Returns null when prerequisites are not met" {
        Mock Test-DownloadPrerequisites { return $null }

        $result = Get-PHP -versionObject @{ fileName = 'php-8.1.0-Win32-vs16-x64.zip'; version = '8.1.0' }

        $result | Should -BeNullOrEmpty
    }

    It "Returns null when prerequisites check fails" {
        Mock Test-DownloadPrerequisites { return @{ temporaryDirectory = $null; message = 'Error'; color = 'Red' } }

        $result = Get-PHP -versionObject @{ fileName = 'php-8.1.0-Win32-vs16-x64.zip'; version = '8.1.0' }

        $result | Should -BeNullOrEmpty
        Should -Invoke Write-Color -ParameterFilter { $message -match 'Error' -and $foreColor -eq 'Red' }
    }

    It "Handles exception gracefully" {
        Mock Test-DownloadPrerequisites { return @{ temporaryDirectory = "$script:TEST_DRIVE\temp\php"; sizeMB = 10 } }
        Mock Get-RemoteFile { throw 'Test exception' }
        Mock Remove-ItemWrapper { return 0 }

        $result = Get-PHP -versionObject @{ fileName = 'php-8.1.0-Win32-vs16-x64.zip'; version = '8.1.0' }

        $result | Should -BeNullOrEmpty
        Should -Invoke Remove-ItemWrapper -Times 1
    }

    It "Returns null if download fails" {
        Mock Test-DownloadPrerequisites { return @{ temporaryDirectory = "$script:TEST_DRIVE\temp\php"; sizeMB = 10 } }
        Mock Get-RemoteFile { return $null }

        $result = Get-PHP -versionObject @{ fileName = 'php-8.1.0-Win32-vs16-x64.zip'; version = '8.1.0' }

        $result.downloadPath | Should -BeNullOrEmpty
        $result.temporaryDirectory | Should -Not -BeNullOrEmpty
        $result.success | Should -BeFalse
    }

    It "Should verify SHA256 hash successfully" {
        $tempDirectory = "$script:TEST_DRIVE\temp\php"
        $fileName = 'php-8.1.0-Win32-vs16-x64.zip'
        $downloadPath = "$tempDirectory\$fileName"
        Mock Test-DownloadPrerequisites { return @{ temporaryDirectory = $tempDirectory; sizeMB = 10 } }
        Mock Get-RemoteFile { return $downloadPath }
        Mock Get-SHA256HashesFromRemote { return @{ $fileName = 'a1b2c3d4e5f67890abcdef1234567890abcdef1234567890abcdef1234567890' } }
        Mock Get-SHA256HashFromFile { return 'a1b2c3d4e5f67890abcdef1234567890abcdef1234567890abcdef1234567890' }
        Mock Test-SHA256HashValid { return $true }

        $result = Get-PHP -versionObject @{ fileName = $fileName; version = '8.1.0' }

        $result.success | Should -BeTrue
        Should -Invoke Get-SHA256HashesFromRemote -Times 1
        Should -Invoke Test-SHA256HashValid -Times 1
    }

    It "Should skip verification when SHA256 hashes download fails" {
        $tempDirectory = "$script:TEST_DRIVE\temp\php"
        $fileName = 'php-8.1.0-Win32-vs16-x64.zip'
        Mock Test-DownloadPrerequisites { return @{ temporaryDirectory = $tempDirectory; sizeMB = 10 } }
        Mock Get-RemoteFile { return "$tempDirectory\$fileName" }
        Mock Get-SHA256HashesFromRemote { return @{} }

        $result = Get-PHP -versionObject @{ fileName = $fileName; version = '8.1.0' }

        $result.success | Should -BeTrue
        Should -Invoke Show-Warning -ParameterFilter { $message -match 'Failed to download SHA256 hashes' }
    }

    It "Should skip verification when hash not found for file" {
        $tempDirectory = "$script:TEST_DRIVE\temp\php"
        $fileName = 'php-8.1.0-Win32-vs16-x64.zip'
        Mock Test-DownloadPrerequisites { return @{ temporaryDirectory = $tempDirectory; sizeMB = 10 } }
        Mock Get-RemoteFile { return "$tempDirectory\$fileName" }
        Mock Get-SHA256HashesFromRemote { return @{ 'other-file.zip' = 'a1b2c3d4...' } }

        $result = Get-PHP -versionObject @{ fileName = $fileName; version = '8.1.0' }

        $result.success | Should -BeTrue
        Should -Invoke Show-Warning -ParameterFilter { $message -match 'SHA256 hash not found' }
    }

    It "Should return null when SHA256 verification fails" {
        $tempDirectory = "$script:TEST_DRIVE\temp\php"
        $fileName = 'php-8.1.0-Win32-vs16-x64.zip'
        $downloadPath = "$tempDirectory\$fileName"
        Mock Test-DownloadPrerequisites { return @{ temporaryDirectory = $tempDirectory; sizeMB = 10 } }
        Mock Get-RemoteFile { return $downloadPath }
        Mock Get-SHA256HashesFromRemote { return @{ $fileName = 'correct-hash' } }
        Mock Get-SHA256HashFromFile { return 'wrong-hash' }
        Mock Test-SHA256HashValid { return $false }
        Mock Remove-ItemWrapper { return 0 }

        $result = Get-PHP -versionObject @{ fileName = $fileName; version = '8.1.0' }

        $result | Should -BeNullOrEmpty
        Should -Invoke Show-Error -ParameterFilter { $message -match 'SHA256 hash verification failed' }
        Should -Invoke Remove-ItemWrapper -ParameterFilter { $path -eq $downloadPath }
    }
}

Describe "Expand-AndConfigurePHP" {
    BeforeAll {
        Mock Add-Type { param ($AssemblyName) }
        Mock Copy-ItemWrapper {
            param ($path, $destination)
            $script:MockFileSystem.Files[$destination] = 'Copied content'
        }
        Mock Remove-ItemWrapper {
            param ($path)
            if ($script:MockFileSystem.Files.ContainsKey($path)) {
                $script:MockFileSystem.Files.Remove($path)
            }
        }
    }

    BeforeEach {
        Reset-MockState
        $script:MockFileSystem.Files["$script:TEST_DRIVE\php\php.ini-development"] = 'development config'
    }

    It "Should extract and configure PHP" {
        Mock Expand-Zip { return 0 }

        $result = Expand-AndConfigurePHP -path "$script:TEST_DRIVE\php.zip" -fileNamePath "$script:TEST_DRIVE\php"

        $result | Should -Be 0
        $script:MockFileSystem.Files.ContainsKey("$script:TEST_DRIVE\php\php.ini") | Should -Be $true
    }

    It "Should handle extraction failure" {
        Mock Expand-Zip { return -1 }

        $result = Expand-AndConfigurePHP -path "$script:TEST_DRIVE\php.zip" -fileNamePath "$script:TEST_DRIVE\php"

        $result | Should -Be -1
    }

    It "Should handle cleanup failure" {
        Mock Remove-ItemWrapper { throw 'Test exception' }

        $result = Expand-AndConfigurePHP -path "$script:TEST_DRIVE\php.zip" -fileNamePath "$script:TEST_DRIVE\php"

        $result | Should -Be -1
    }
}

Describe "Set-Opcache" {
    BeforeAll {
        Mock Set-ContentWrapper {
            param ($path, $value, $encoding = $null)
            $script:MockFileSystem.Files[$path] = $value -join "`n"
            return 0
        }
        Mock Get-ContentWrapper {
            param ($path)
            if ($script:MockFileSystem.Files.ContainsKey($path)) {
                $content = $script:MockFileSystem.Files[$path]
                return $content -split "`n"
            }
            throw "File not found in mock system: $path"
        }
    }

    BeforeEach {
        Reset-MockState
        $script:MockFileSystem.Files["$script:TEST_DRIVE\php\php.ini"] = @(
            ';extension_dir = "ext"'
            ';zend_extension = opcache'
            ';opcache.enable = 1'
            ';opcache.enable_cli = 1'
        ) -join "`n"
    }

    It "Should enable Opcache successfully" {
        $code = Set-Opcache -version '8.1' -phpPath "$script:TEST_DRIVE\php"

        $code | Should -Be 0
        $content = $script:MockFileSystem.Files["$script:TEST_DRIVE\php\php.ini"]
        $content | Should -Match 'extension_dir = "ext"'
        $content | Should -Match 'zend_extension = opcache'
        $content | Should -Match 'opcache\.enable = 1'
        $content | Should -Match 'opcache\.enable_cli = 1'
    }

    It "Should handle missing php.ini" {
        $script:MockFileSystem.Files.Remove("$script:TEST_DRIVE\php\php.ini")

        $code = Set-Opcache -version '8.1' -phpPath "$script:TEST_DRIVE\php"
        $code | Should -Be -1
    }

    It "Returns -1 when opcache configuration fails" {
        Mock Set-ContentWrapper { return -1 }

        $code = Set-Opcache -version '8.1' -phpPath "$script:TEST_DRIVE\php"

        $code | Should -Be -1
        Should -Invoke Show-Error -ParameterFilter { $message -like '*Failed to configured Opcache for PHP version 8.1*' }
    }

    It "Should handle exception gracefully" {
        Mock Get-ContentWrapper { throw 'Error reading file' }

        $code = Set-Opcache -version '8.1' -phpPath "$script:TEST_DRIVE\php"
        $code | Should -Be -1
    }
}

Describe "Set-TempDirectories" {
    BeforeAll {
        Mock Set-ContentWrapper {
            param ($path, $value, $encoding = $null)
            $script:MockFileSystem.Files[$path] = $value -join "`n"
            return 0
        }
        Mock Get-ContentWrapper {
            param ($path)
            if ($script:MockFileSystem.Files.ContainsKey($path)) {
                $content = $script:MockFileSystem.Files[$path]
                return $content -split "`n"
            }
            throw "File not found in mock system: $path"
        }
    }

    BeforeEach {
        Mock New-Directory { return 0 }
        Reset-MockState
        $script:MockFileSystem.Files["$script:TEST_DRIVE\php\php.ini"] = @(
            ';sys_temp_dir = "/tmp"'
            ';upload_tmp_dir ='
            ';extension_dir = "ext"'
        ) -join "`n"
    }

    It "Should configure temp directories successfully" {
        $code = Set-TempDirectories -version '8.1' -phpPath "$script:TEST_DRIVE\php"

        $code | Should -Be 0
        $content = $script:MockFileSystem.Files["$script:TEST_DRIVE\php\php.ini"]
        $content | Should -BeLike "*sys_temp_dir=`"$script:TEST_DRIVE\php\tmp`"*"
        $content | Should -BeLike "*upload_tmp_dir=`"$script:TEST_DRIVE\php\tmp`"*"
    }

    It "Should return -1 when directory creation fails" {
        Mock New-Directory { return -1 }

        $code = Set-TempDirectories -version '8.1' -phpPath "$script:TEST_DRIVE\php"

        $code | Should -Be -1
        Should -Invoke Show-Error -ParameterFilter { $message -like '*Failed to create temp directory for PHP version 8.1*' }
    }

    It "Should handle missing php.ini" {
        $script:MockFileSystem.Files.Remove("$script:TEST_DRIVE\php\php.ini")

        $code = Set-TempDirectories -version '8.1' -phpPath "$script:TEST_DRIVE\php"
        $code | Should -Be -1
    }

    It "Should return -1 when setting temp directories fails" {
        Mock Set-ContentWrapper { return -1 }

        $code = Set-TempDirectories -version '8.1' -phpPath "$script:TEST_DRIVE\php"

        $code | Should -Be -1
        Should -Invoke Show-Error -ParameterFilter { $message -like '*Failed to set temp directories for PHP version 8.1*' }
    }

    It "Should return -1 when reading php.ini fails" {
        Mock Get-ContentWrapper { throw 'Error reading file' }

        $code = Set-TempDirectories -version '8.1' -phpPath "$script:TEST_DRIVE\php"
        $code | Should -Be -1
    }
}

Describe "Select-Version" {
    BeforeEach {
        Reset-MockState
        $script:MockUserInput = ''
    }

    It "Should return single version when only one available" {
        $versions = @{
            'Archives' = @(@{ version = '8.1.0'; fileName = 'php-8.1.0.zip' })
        }

        $result = Select-Version -matchingVersions $versions -version '8.1'

        $result.version | Should -Be '8.1.0'
    }

    It "Should return null when user cancels" {
        $versions = @{
            'Archives' = @(
                @{ version = '8.1.0'; fileName = 'php-8.1.0.zip' },
                @{ version = '8.1.1'; fileName = 'php-8.1.1.zip' }
            )
        }
        $script:MockUserInput = ''

        $result = Select-Version -matchingVersions $versions -version '8.1'

        $result | Should -Be $null
    }

    It "Returns null when user provides invalid input" {
        $versions = @{
            'Archives' = @(
                @{ version = '8.1.0'; fileName = 'php-8.1.0.zip' },
                @{ version = '8.1.1'; fileName = 'php-8.1.1.zip' }
            )
        }
        $script:MockUserInput = 'invalid'

        $result = Select-Version -matchingVersions $versions -version '8.1'

        $result | Should -Be $null
    }

    It "Should return selected version when user provides valid input" {
        $versions = @{
            'Archives' = @(
                @{ version = '8.1.0'; arch = 'x64'; buildType = 'TS'; fileName = 'php-8.1.0.zip' },
                @{ version = '8.1.1'; arch = 'x64'; buildType = 'TS'; fileName = 'php-8.1.1.zip' }
            )
        }
        $script:MockUserInput = '1'

        $result = Select-Version -matchingVersions $versions -version '8.1' -arch 'x64' -buildType 'TS'

        $result.version | Should -Be '8.1.1'
    }
}

Describe "Install-PHP" {
    BeforeEach {
        Mock Show-SpinnerWhileJob {
            param ($scriptBlock, $message, $noClear, $argumentList, $rethrow)
            $result = & $scriptBlock @argumentList
            return $result.pvmData
        }
        Reset-MockState
        $script:MockUserInput = ''
        $script:MockFileSystem.Files["$script:TEST_DRIVE\pvm\pvm"] = 'PVM executable'

        $mockLinks = @(
            @{ href = '/downloads/releases/php-8.1.15-Win32-vs16-x64.zip' }
        )
        Set-MockWebResponse -url $script:PHP_WIN_ARCHIVES_URL -links $mockLinks
        Set-MockWebResponse -url $script:PHP_WIN_RELEASES_URL -links $mockLinks
    }

    It "Should install PHP successfully" {
        Mock Get-MatchingPHPVersions { return $null }
        $script:MockUserInput = '0'
        Mock Get-PHP { return @{ downloadPath = "$script:TEST_DRIVE\php"; success = $true } }
        Mock Expand-AndConfigurePHP { return 0 }
        Mock Remove-ItemWrapper { return 0 }
        Mock Test-FileNotExists { return $false }
        Mock Set-Opcache { return 0 }
        Mock Set-TempDirectories { return 0 }

        $result = Install-PHP -version '8.1'

        $result | Should -Be 0
    }

    It "Should return -1 if version already installed" {
        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
    }

    It "Returns -1 when user declines family version install" {
        Mock Get-CurrentPHPVersion { return @{ version = '7.4.9' } }
        Mock Get-MatchingPHPVersions { return @(
            @{ version = '7.4.9'; arch = 'x64'; buildType = 'TS'; fileName = 'php-7.4.9-Win32-vs16-x64.zip' },
            @{ version = '8.0.9'; arch = 'x64'; buildType = 'TS'; fileName = 'php-8.0.9-Win32-vs16-x64.zip' },
            @{ version = '8.1.9'; arch = 'x64'; buildType = 'TS'; fileName = 'php-8.1.9-Win32-vs16-x64.zip' },
            @{ version = '8.1.12'; arch = 'x64'; buildType = 'TS'; fileName = 'php-8.1.12-Win32-vs16-x64.zip' }
        ) }
        $script:MockUserInput = 'n'

        $result = Install-PHP -version '8'

        $result | Should -Be -1
        Should -Invoke Write-Gray -Exactly 1 -ParameterFilter { $message -like '*Installation cancelled*' }
    }

    It "Installs PHP when user accepts family version install" {
        Mock Get-PHP { return @{ downloadPath = "$script:TEST_DRIVE\php"; success = $true } }
        Mock Get-MatchingPHPVersions { return @('7.4.9', '8.0.9', '8.1.9', '8.1.12') }
        Mock Read-HostLabelled {
            if ($prompt -match 'Would you like to install another version from') { return 'y' }
            if ($prompt -eq "Enter the [number] of your selection (or press Enter to cancel)") { return '0' }
        }
        Mock Expand-AndConfigurePHP { return 0 }
        Mock Remove-ItemWrapper { return 0 }
        Mock Test-FileNotExists { return $false }
        Mock Set-Opcache { return 0 }
        Mock Set-TempDirectories { return 0 }

        $result = Install-PHP -version '8'

        $result | Should -Be 0
    }

    It "Returns -1 when user selection is null" {
        Mock Get-MatchingPHPVersions { return $null }
        Mock Select-Version { return $null }

        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
        Should -Invoke Write-Gray -Exactly 1 -ParameterFilter { $message -like '*Installation cancelled*' }
    }

    It "Returns -1 when user selection is already installed" {
        Mock Get-MatchingPHPVersions { return $null }
        Mock Select-Version { return @{ version = '8.1.15'; fileName = 'php-8.1.15-Win32-vs16-x64.zip' } }
        Mock Test-PHPVersionInstalled { return $true }

        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
        Should -Invoke Write-Gray -Exactly 1 -ParameterFilter { $message -like "*Version '8.1.15' already installed*" }
    }

    It "Returns -1 when user selection cannot be installed" {
        Mock Get-MatchingPHPVersions { return @('7.4.9', '8.0.9', '8.1.9', '8.1.12') }
        Mock Read-HostLabelled {
            if ($prompt -match 'Would you like to install another version from') { return 'y' }
            if ($prompt -eq "Enter the [number] of your selection (or press Enter to cancel)") { return '0' }
        }
        Mock Get-PHP { return $null }

        $result = Install-PHP -version '8'

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -Exactly 1 -ParameterFilter { $message -like '*Failed to download PHP version 8.1.15*' }
    }

    It "Handles exception gracefully" {
        Mock Test-PHPVersionInstalled { return $false }
        Mock Get-MatchingPHPVersions { return @('7.4.9', '8.0.9', '8.1.9', '8.1.12') }
        Mock Read-HostLabelled { throw 'Test exception' }

        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
    }

    It "Should handle no matching versions found" {
        Set-MockWebResponse -url $script:PHP_WIN_ARCHIVES_URL -links @()
        Set-MockWebResponse -url $script:PHP_WIN_RELEASES_URL -links @()

        $result = Install-PHP -version '9.0'

        $result | Should -Be -1
    }

    It "Should handle download failure" {
        $script:MockFileSystem.DownloadFails = $true
        Mock Get-PHP { return @{ temporaryDirectory = "$script:TEST_DRIVE\temp"; success = $false } }
        Mock Remove-ItemWrapper { return 0 }
        Mock Get-PHPVersions {
            return @{
                Releases = @{
                    filename = 'php-8.1.33-Win32-vs16-x64.zip'
                    href = '/downloads/releases/php-8.1.33-Win32-vs16-x64.zip'
                    version = '8.1.33'
                }
            }
        }

        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -Exactly 1 -ParameterFilter { $message -like "*Failed to download PHP version 8.1*" }
    }

    It "Should handle extraction failure" {
        Mock Get-PHP { return @{ downloadPath = "$script:TEST_DRIVE\php"; temporaryDirectory = "$script:TEST_DRIVE\temp"; success = $true } }
        Mock Remove-ItemWrapper { return 0 }
        Mock Expand-AndConfigurePHP { return -1 }
        Mock Get-PHPVersions {
            return @{
                Releases = @{
                    filename = 'php-8.1.33-Win32-vs16-x64.zip'
                    href = '/downloads/releases/php-8.1.33-Win32-vs16-x64.zip'
                    version = '8.1.33'
                }
            }
        }

        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -Exactly 1 -ParameterFilter { $message -like "*Failed to extract PHP version 8.1*" }
    }

    It "Should handle missing php.ini" {
        Mock Get-PHP { return @{ downloadPath = "$script:TEST_DRIVE\php"; temporaryDirectory = "$script:TEST_DRIVE\temp"; success = $true } }
        Mock Remove-ItemWrapper { return 0 }
        Mock Expand-AndConfigurePHP { return 0 }
        Mock Test-FileNotExists { return $true }
        Mock Get-PHPVersions {
            return @{
                Releases = @{
                    filename = 'php-8.1.33-Win32-vs16-x64.zip'
                    href = '/downloads/releases/php-8.1.33-Win32-vs16-x64.zip'
                    version = '8.1.33'
                }
            }
        }

        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -Exactly 1 -ParameterFilter { $message -like "*Failed to find php.ini for PHP version 8.1*" }
    }

    It "Should prompt for family version when other versions exist" {
        Mock Get-MatchingPHPVersions { return @('8.1.3', '8.1.9', '8.1.12') }
        Mock Get-PHPVersions { return @{} }
        $script:MockUserInput = 'y'

        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
    }

    It "Should cancel when user declines family version install" {
        $script:MockUserInput = 'n'

        $result = Install-PHP -version '8.1'

        $result | Should -Be -1
    }
}
