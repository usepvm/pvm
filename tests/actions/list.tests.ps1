
BeforeAll {
    if (-not $Global:CurrentTestDrive) {
        $currentFileName = Split-Path -Path $PSCommandPath -Leaf
        $msg = "`nTest Drive is not set for '$currentFileName'"
        $line = "`n$('=' * $msg.Length)"
        $errorMessage = $line + $msg + $line
        throw " `n$errorMessage"
    }

    $script:TEST_DRIVE = $Global:CurrentTestDrive

    $script:PHP_WIN_ARCHIVES_URL = $Global:PVMConfig.links.phpWinArchives
    $script:PHP_WIN_RELEASES_URL = $Global:PVMConfig.links.phpWinReleases

    Mock Show-Message { }
    Mock Show-LabelledError { }
    Mock Write-Cyan { }
    Mock Write-Gray { }
    Mock Add-LogEntry { return 0 }

    Mock New-Directory { return 0 }
    Mock Get-SourceUrls {
        return @{
            'releases' = $script:PHP_WIN_RELEASES_URL
            'archives' = $script:PHP_WIN_ARCHIVES_URL
        }
    }
    Mock Get-CurrentPHPVersion { return @{ version = '8.2.0' } }
    Mock Get-InstalledPHPVersions { return @('php8.2.0', 'php8.1.5', 'php7.4.33') }
}

Describe "Get-FromSource" {
    BeforeEach {
        Mock Show-SpinnerWhileJob {
            param ($scriptBlock, $message, $noClear, $argumentList, $rethrow)
            $result = & $scriptBlock @argumentList
            return $result.pvmData
        }
        if (Test-Path "$script:TEST_DRIVE\data") {
            Remove-Item -Path "$script:TEST_DRIVE\data" -Force -Recurse -ErrorAction SilentlyContinue
        }

        Mock Test-OS64Bit { return $true }
    }

    It "Should fetch and filter PHP versions from source" {
        $mockLinks = @(
            @{ href = $null },
            @{ href = 'php-8.2.0-Win32-x64.zip' },
            @{ href = 'php-8.1.5-Win32-x64.zip' },
            @{ href = 'php-7.4.33-Win32-x64.zip' },
            @{ href = 'php-8.2.0-Win32-x86.zip' },
            @{ href = 'php-debug-8.2.0-Win32-x64.zip' },
            @{ href = 'php-devel-8.2.0-Win32-x64.zip' },
            @{ href = 'php-test-pack-8.3.32.zip' }
            @{ href = 'php-8.2.0-nts-Win32-x64.zip' }
        )
        Mock Invoke-WebRequestWrapper {
            return @{ Links = $mockLinks }
        }
        Mock Save-CachedData { }

        $result = Get-FromSource

        $result | Should -Not -BeNullOrEmpty
        $result.Keys | Should -Contain 'Archives'
        $result.Keys | Should -Contain 'Releases'

        # Verify filtering worked (should exclude debug, devel, nts, and x86)
        $allVersions = $result['Archives'] + $result['Releases']
        $allVersions | Should -Not -Contain 'php-debug-8.2.0-Win32-x64.zip'
        $allVersions | Should -Not -Contain 'php-devel-8.2.0-Win32-x64.zip'
        $allVersions | Should -Not -Contain 'php-8.2.0-nts-Win32-x64.zip'
        $allVersions | Should -Not -Contain 'php-8.2.0-Win32-x86.zip'
    }

    It "Should exclude archive entries with exact versions in releases" {
        Mock Invoke-WebRequestWrapper {
            param ($uri)
            if ($uri -like '*archives') {
                return @{ Links = @(
                    @{ href = 'php-8.2.0-Win32-x64.zip' },
                    @{ href = 'php-8.1.9-Win32-x64.zip' },
                    @{ href = 'php-8.2.1-Win32-x64.zip' }
                ) }
            }

            return @{ Links = @(
                @{ href = 'php-8.2.0-Win32-x64.zip' },
                @{ href = 'php-8.2.10-Win32-x64.zip' }
            ) }
        }

        $result = Get-FromSource

        $result.Releases.version | Should -Contain '8.2.0'
        $result.Archives.version | Should -Not -Contain '8.2.0'
        $result.Archives.version | Should -Contain '8.1.9'
        $result.Archives.version | Should -Contain '8.2.1'
    }

    It "Should return empty list" {
        Mock Invoke-WebRequestWrapper {
            return @{ Links = @() }
        }
        Mock Save-CachedData { }

        $result = Get-FromSource

        $result | Should -BeOfType [hashtable]
        $result.Count | Should -Be 0
    }

    It "Should handles job failure" {
        Mock Show-SpinnerWhileJob { throw 'Job error' }
        Mock Add-LogEntry { return 0 }

        $result = Get-FromSource

        $result | Should -BeOfType [hashtable]
        $result.Keys.Count | Should -Be 0
    }

    It "Should handle web request failure" {
        Mock Invoke-WebRequestWrapper { throw 'Network error' }
        Mock Add-LogEntry { return 0 }

        $result = Get-FromSource

        $result | Should -BeOfType [hashtable]
        $result.Keys.Count | Should -Be 0
    }
}

Describe "Get-PHPListToInstall" {
    It "Returns empty object when cache and/or source not working" {
        Mock Get-OrUpdateCache { return $null }

        $result = Get-PHPListToInstall

        $result.Count | Should -Be 0
    }

    It "Should read from cache" {
        Mock Test-FileExists { return $true }
        $timeWithinLastWeek = (Get-Date).AddHours(-160).ToString('yyyy-MM-ddTHH:mm:ss.fffffffK')
        Mock Get-ItemWrapper { return @{ LastWriteTime = $timeWithinLastWeek } }
        Mock Get-DataFromCache {
            return @{
                'Archives' = @('php-8.1.0-Win32-x64.zip')
                'Releases' = @('php-8.2.0-Win32-x64.zip')
            }
        }

        $result = Get-PHPListToInstall

        $result | Should -Not -BeNullOrEmpty
        $result.Archives | Should -Not -BeNullOrEmpty
        $result.Releases | Should -Not -BeNullOrEmpty
        Should -Invoke Get-DataFromCache -Exactly 1
    }

    It "Should fetch from source when cache is empty" {
        Mock Test-CanUseCache { return $true }
        Mock Get-DataFromCache { return @{} }
        Mock Save-CachedData { return 0 }
        Mock Get-FromSource {
            return @{
                'Archives' = @('php-8.1.0-Win32-x64.zip')
                'Releases' = @('php-8.2.0-Win32-x64.zip')
            }
        }

        $result = Get-PHPListToInstall

        $result | Should -Not -BeNullOrEmpty
        $result.Archives | Should -Not -BeNullOrEmpty
        $result.Releases | Should -Not -BeNullOrEmpty
        Should -Invoke Get-DataFromCache -Exactly 1
        Should -Invoke Get-FromSource -Exactly 1
    }

    It "Should fetch from source" {
        Mock Test-CanUseCache { return $false }
        Mock Save-CachedData { return 0 }
        Mock Get-FromSource {
            return @{
                'Archives' = @('php-8.1.0-Win32-x64.zip')
                'Releases' = @('php-8.2.0-Win32-x64.zip')
            }
        }

        $result = Get-PHPListToInstall

        $result | Should -Not -BeNullOrEmpty
        $result.Archives | Should -Not -BeNullOrEmpty
        $result.Releases | Should -Not -BeNullOrEmpty
        Should -Invoke Get-FromSource -Exactly 1
    }

    It "Handles exceptions gracefully" {
        Mock Test-CanUseCache { throw 'Cache error' }
        $result = Get-PHPListToInstall
        $result | Should -BeNullOrEmpty
    }
}

Describe "Get-AvailablePHPVersions" {
    BeforeEach {
        Mock Show-SpinnerWhileJob {
            param ($scriptBlock, $message, $noClear, $argumentList, $rethrow)
            $result = & $scriptBlock @argumentList
            return $result.pvmData
        }
    }

    It "Should handle x86 architecture" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0';
            })
            'Releases' = @(@{
                link = 'php-7.1.0-Win32-x86.zip'
                buildType = 'TS'; arch = 'x86'; version = '7.1.0'
            })
        }}

        $code = Get-AvailablePHPVersions -arch 'x86'

        $code | Should -Be 0
    }

    It "Should handle x64 architecture" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0';
            })
            'Releases' = @(@{
                link = 'php-7.1.0-Win32-x86.zip'
                buildType = 'TS'; arch = 'x86'; version = '7.1.0'
            })
        }}

        $code = Get-AvailablePHPVersions -arch 'x64'

        $code | Should -Be 0
    }

    It "Should handle TS build type" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0';
            })
            'Releases' = @(@{
                link = 'php-7.1.0-Win32-nts-x64.zip'
                buildType = 'NTS'; arch = 'x64'; version = '7.1.0'
            })
        }}

        $code = Get-AvailablePHPVersions -buildType 'ts'

        $code | Should -Be 0
    }

    It "Should handle NTS build type" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0';
            })
            'Releases' = @(@{
                link = 'php-7.1.0-Win32-nts-x64.zip'
                buildType = 'NTS'; arch = 'x64'; version = '7.1.0'
            })
        }}

        $code = Get-AvailablePHPVersions -buildType 'nts'

        $code | Should -Be 0
    }

    It "Should read from cache by default" {
        Mock Get-DataFromCache {
            return @{
                'Archives' = @('php-8.1.0-Win32-x64.zip')
                'Releases' = @('php-8.2.0-Win32-x64.zip')
            }
        }
        Mock Test-FileExists { return $true }
        $timeWithinLastWeek = (Get-Date).AddHours(-160).ToString('yyyy-MM-ddTHH:mm:ss.fffffffK')
        Mock Get-ItemWrapper { return @{ LastWriteTime = $timeWithinLastWeek } }

        $code = Get-AvailablePHPVersions

        $code | Should -Be 0
        Should -Invoke Get-DataFromCache -Exactly 1
    }

    It "Display available versions matching filter" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0'
            })
            'Releases' = @(@{
                link = 'php-7.2.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.2.0'
            })
        }}
        $code = Get-AvailablePHPVersions -term '7.1'
        $code | Should -Be 0
    }

    It "Return -1 when no available versions matching filter" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0'
            })
            'Releases' = @(@{
                link = 'php-7.2.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.2.0'
            })
        }}
        $code = Get-AvailablePHPVersions -term '9.1'
        $code | Should -Be -1
    }

    It "Return -1 when no installed versions matching filter" {
        Mock Get-InstalledPHPVersions { return @('8.2.0', '8.2.0', '8.1.5') }
        $code = Show-InstalledPHPVersions -term '9.1'
        $code | Should -Be -1
    }

    It "Should fetch from source when cache is empty" {
        Mock Test-CanUseCache { return $true }
        Mock Get-DataFromCache { return @{} }
        Mock Save-CachedData { return 0 }
        Mock Get-FromSource {
            return @{
                'Archives' = @('php-8.1.0-Win32-x64.zip')
                'Releases' = @('php-8.2.0-Win32-x64.zip')
            }
        }

        $code = Get-AvailablePHPVersions

        $code | Should -Be 0
        Should -Invoke Get-DataFromCache -Exactly 1
        Should -Invoke Get-FromSource -Exactly 1
    }

    It "Should force fetch from source when cache not exists" {
        Mock Test-FileExists { return $false }
        Mock Get-DataFromCache { }
        Mock Save-CachedData { return 0 }
        Mock Get-FromSource {
            return @{
                'Archives' = @('php-8.1.0-Win32-x64.zip')
                'Releases' = @('php-8.2.0-Win32-x64.zip')
            }
        }

        $code = Get-AvailablePHPVersions

        $code | Should -Be 0
        Should -Not -Invoke Get-DataFromCache
        Should -Invoke Get-FromSource -Exactly 1
    }

    It "Should display versions in correct format" {
        Mock Get-PHPListToInstall {
            return [pscustomobject]@{
                'Archives' = @(@{
                    buildType = 'NTS';
                    version = '8.1.0';
                    link = 'php-8.1.0-Win32-x64.zip';
                    arch = 'x86'
                })
                'Releases' = @(@{
                    buildType = 'NTS';
                    version = '8.2.0';
                    link = 'php-8.2.0-Win32-x64.zip';
                    arch = 'x64';
                })
            }
        }
        Mock Test-FileExists { return $true }
        $timeWithinLastWeek = (Get-Date).AddHours(-160).ToString('yyyy-MM-ddTHH:mm:ss.fffffffK')
        Mock Get-ItemWrapper { return @{ LastWriteTime = $timeWithinLastWeek } }

        $code = Get-AvailablePHPVersions

        $code | Should -Be 0
        Should -Invoke Write-Cyan -ParameterFilter { $message -like '*Available Versions*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*Archives*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*Releases*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*8.1.0*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*8.2.0*' }
    }

    It "Returns -1 on empty list" {
        Mock Get-PHPListToInstall { return @{} }

        $result = Get-AvailablePHPVersions

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -Exactly 1 -ParameterFilter {
            $message -like '*No PHP versions found in the source. Please check your internet connection or the source URLs*'
        }
    }

    It "Returns -1 on empty archive and release list" {
        Mock Get-PHPListToInstall { return @{ 'Archives' = @(); 'Releases' = @() } }

        $result = Get-AvailablePHPVersions

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -Exactly 1 -ParameterFilter {
            $message -like '*No PHP versions found in the source. Please check your internet connection or the source URLs*'
        }
    }

    It "Should show only releases when source is releases" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0'
            })
            'Releases' = @(@{
                link = 'php-7.2.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.2.0'
            })
        }}

        $code = Get-AvailablePHPVersions -source 'releases'

        $code | Should -Be 0
        Should -Invoke Show-Message -ParameterFilter { $message -like '*Releases (*' }
        Should -Not -Invoke Show-Message -ParameterFilter { $message -like '*Archives (*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*7.2.0*' }
        Should -Not -Invoke Show-Message -ParameterFilter { $message -like '*7.1.0*' }
    }

    It "Should show only archives when source is archives" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0'
            })
            'Releases' = @(@{
                link = 'php-7.2.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.2.0'
            })
        }}

        $code = Get-AvailablePHPVersions -source 'archives'

        $code | Should -Be 0
        Should -Invoke Show-Message -ParameterFilter { $message -like '*Archives (*' }
        Should -Not -Invoke Show-Message -ParameterFilter { $message -like '*Releases (*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*7.1.0*' }
        Should -Not -Invoke Show-Message -ParameterFilter { $message -like '*7.2.0*' }
    }

    It "Should mention source in error when no versions match" {
        Mock Get-PHPListToInstall { return @{
            'Archives' = @(@{
                link = 'php-7.1.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.1.0'
            })
            'Releases' = @(@{
                link = 'php-7.2.0-Win32-x64.zip'
                buildType = 'TS'; arch = 'x64'; version = '7.2.0'
            })
        }}

        $code = Get-AvailablePHPVersions -source 'releases' -term '9.9'

        $code | Should -Be -1
        Should -Invoke Show-LabelledError -ParameterFilter { $message -like "*in 'releases' matching '9.9'*" }
    }

    It "Should handle exceptions gracefully" {
        Mock Get-PHPListToInstall { throw 'Error' }
        Mock Add-LogEntry { return 0 }

        $result = Get-AvailablePHPVersions

        $result | Should -Be -1
    }
}

Describe "Show-InstalledPHPVersions" {
    It "Should display installed versions with current version marked" {
        Mock Get-CurrentPHPVersion { return @{
            version = '8.2.0'
            arch = 'x64'
            buildType = 'nts'
        }}
        Mock Get-InstalledPHPVersions { return @(
            @{ version = '8.2.0'; arch = 'x64'; buildType = 'NTS' }
            @{ version = '8.1.5'; arch = 'x64'; buildType = 'NTS' }
            @{ version = '7.4.33'; arch = 'x64'; buildType = 'NTS' }
        )}

        $code = Show-InstalledPHPVersions

        $code | Should -Be 0
        Should -Invoke Write-Cyan -ParameterFilter { $message -like '*Installed Versions*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*8.2.0*(Current)*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*8.1.5*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*7.4.33*' }
    }

    It "Display installed versions matching filter" {
        Mock Get-InstalledPHPVersions { return @(
            @{ version = '8.2.0'; arch = 'x64'; buildType = 'NTS' }
            @{ version = '8.2.0'; arch = 'x64'; buildType = 'TS' }
            @{ version = '8.1.5'; arch = 'x64'; buildType = 'NTS' }
        )}
        $code = Show-InstalledPHPVersions -term '8.2'
        $code | Should -Be 0
    }

    It "Return -1 when no installed versions matching filter" {
        Mock Get-InstalledPHPVersions { return @(
            @{ version = '8.2.0'; arch = 'x64'; buildType = 'NTS' }
            @{ version = '8.2.0'; arch = 'x64'; buildType = 'TS' }
            @{ version = '8.1.5'; arch = 'x64'; buildType = 'NTS' }
        )}

        $code = Show-InstalledPHPVersions -term '8.3'

        $code | Should -Be -1
        Should -Invoke Show-LabelledError -ParameterFilter { $message -like "*No PHP versions found matching '8.3'*" }
    }

    It "Should handle no installed versions" {
        Mock Get-CurrentPHPVersion { return @{ version = '' } }
        Mock Get-InstalledPHPVersions { return @() }

        $null = Show-InstalledPHPVersions

        Should -Invoke Show-LabelledError -ParameterFilter { $message -like '*No PHP versions found*' }
    }

    It "Should handle duplicate versions" {
        Mock Get-CurrentPHPVersion { return @{
            version = '8.2.0'
            arch = 'x64'
            buildType = 'NTS'
        }}
        Mock Get-InstalledPHPVersions { return @(
            @{ version = '8.2.0'; arch = 'x64'; buildType = 'NTS' }
            @{ version = '8.2.0'; arch = 'x64'; buildType = 'NTS' }
            @{ version = '8.1.5'; arch = 'x64'; buildType = 'NTS' }
        )}

        $null = Show-InstalledPHPVersions

        # Should only display unique versions
        Should -Invoke Show-Message -ParameterFilter { $message -like '*8.2.0*' } -Exactly 1
    }

    It "Should handle no current version set" {
        Mock Get-CurrentPHPVersion { return @{ version = '' } }
        Mock Get-InstalledPHPVersions { return @(
            @{ version = '8.2.0'; arch = 'x64'; buildType = 'NTS' }
            @{ version = '8.1.5'; arch = 'x64'; buildType = 'NTS' }
        )}

        $null = Show-InstalledPHPVersions

        Should -Invoke Show-Message -ParameterFilter { $message -like '*8.2.0*' -and $message -notlike '*(Current)*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*8.1.5*' -and $message -notlike '*(Current)*' }
    }

    It "Should handle exceptions gracefully" {
        Mock Get-CurrentPHPVersion { throw 'Error getting current version' }
        Mock Add-LogEntry { return 0 }

        { Show-InstalledPHPVersions } | Should -Not -Throw
    }
}

Describe "Get-PHPVersionsList" {
    It "Displays available versions" {
        Mock Get-AvailablePHPVersions { return 0 }

        $result = Get-PHPVersionsList -available $true

        $result | Should -Be 0
        Should -Invoke Get-AvailablePHPVersions -Exactly 1
    }

    It "Displays installed versions" {
        Mock Show-InstalledPHPVersions { return 0 }

        $result = Get-PHPVersionsList

        $result | Should -Be 0
        Should -Invoke Show-InstalledPHPVersions -Exactly 1
    }
}
