
BeforeAll {
    if (-not $Global:CurrentTestDrive) {
        $currentFileName = Split-Path -Path $PSCommandPath -Leaf
        $msg = "`nTest Drive is not set for '$currentFileName'"
        $line = "`n$('=' * $msg.Length)"
        $errorMessage = $line + $msg + $line
        throw " `n$errorMessage"
    }

    $script:TEST_DRIVE = $Global:CurrentTestDrive

    Import-Module -Name PowerShellGet -ErrorAction SilentlyContinue

    Mock Show-Error { }
    Mock Show-Warning { }
    Mock Show-Message { }
    Mock Show-Success { }
    Mock Show-Info { }
    Mock Show-LabelledMessage { }
    Mock Show-LabelledError { }
    Mock Show-LabelledWarning { }
    Mock Show-LabelledSuccess { }
    Mock Show-LabelledInfo { }
    Mock Write-Color { }
    Mock Write-White { }
    Mock Write-Gray { }
    Mock Write-Cyan { }
    Mock New-Line { }
    Mock Add-LogEntry { return 0 }
}

Describe "Invoke-Help" {
    It "Should display help for setup command" {
        $result = Invoke-Help -arguments @('setup')
        $result | Should -Be 0
    }

    It "Should return -1 for non-existent usage" {
        $result = Invoke-Help -arguments @('nonexistent')
        $result | Should -Be -1
    }

    It "Should display general help when no command is provided" {
        $result = Invoke-Help -arguments @()
        $result | Should -Be 0
    }
}

Describe "Invoke-Version" {
    It "Should show version and return 0" {
        Mock Show-PVMVersion { }
        $result = Invoke-Version

        $result | Should -Be 0
        Should -Invoke Show-PVMVersion -Times 1
    }
}

Describe "Invoke-Setup" {
    BeforeEach {
        Mock Test-PVMNotSetup { return $false }
        Mock Initialize-PVM { return 0 }
        Mock Optimize-SystemPath { return 0 }
        Mock Initialize-EnvironmentDirectoriesAndFiles { return 0 }
        Mock New-EnvFile { return 0 }
        Mock Wait-ForEnvEdit { }
    }

    It "Should return 0 when PVM is already setup" {
        Mock Test-PVMNotSetup { return $false }

        $result = Invoke-Setup
        $result | Should -Be 0

        Should -Invoke Test-PVMNotSetup -Times 1
        Should -Invoke Initialize-PVM -Times 0
        Should -Invoke Initialize-EnvironmentDirectoriesAndFiles -Times 0
        Should -Invoke New-EnvFile -Times 0
        Should -Invoke Optimize-SystemPath -Times 1
    }

    It "Should setup PVM when not already setup" {
        Mock Test-PVMNotSetup { return $true }
        Mock Initialize-PVM { return 0 }

        $result = Invoke-Setup
        $result | Should -Be 0

        Should -Invoke Test-PVMNotSetup -Times 1
        Should -Invoke Initialize-PVM -Times 1
        Should -Invoke Initialize-EnvironmentDirectoriesAndFiles -Times 1
        Should -Invoke New-EnvFile -Times 1
        Should -Invoke Optimize-SystemPath -Times 1
    }

    It "Should display warning when system path optimization fails" {
        Mock Optimize-SystemPath { return -1 }

        $result = Invoke-Setup
        $result | Should -Be 0

        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Failed to optimize system path*' }
    }

    It "Should pause for env edit after creating env file" {
        Mock Test-PVMNotSetup { return $true }
        Mock New-EnvFile { return 0 }
        Mock Wait-ForEnvEdit { }
        Mock Initialize-PVM { return 0 }

        $result = Invoke-Setup
        $result | Should -Be 0

        Should -Invoke New-EnvFile -Times 1
        Should -Invoke Wait-ForEnvEdit -Times 1
        Should -Invoke Initialize-PVM -Times 1
    }

    It "Returns -1 when PVM fails to initialize" {
        Mock Test-PVMNotSetup { return $true }
        Mock Initialize-PVM { return -1 }

        $result = Invoke-Setup
        $result | Should -Be -1
    }
}

Describe "Invoke-Current" {
    It "Should display current PHP version and extensions when version is set" {
        Mock Get-PHPStatus {
            return @(
                @{ name = 'Xdebug'; version = '3.2.0'; copyright = 'Xdebug'; color = 'DarkGreen'; status = 'Enabled' },
                @{ name = 'Zend Opcache'; version = '8.2.0'; copyright = 'Zend'; color = 'DarkYellow'; status = 'Disabled' }
            )
        }
        Mock Get-CurrentPHPVersion { return @{
                version   = '8.2.0'
                arch      = 'x64'
                buildType = 'TS'
                path      = 'C:\PHP\8.2.0'
            } }
        $result = Invoke-Current

        $result | Should -Be 0
        Should -Invoke Get-CurrentPHPVersion -Times 1
        Should -Invoke Show-Message -ParameterFilter { $message -like '*Running version: PHP 8.2.0*' }
        Should -Invoke Write-White -ParameterFilter { $message -like '*xdebug v3.2.0*' }
        Should -Invoke Write-White -ParameterFilter { $message -like '*opcache v8.2.0*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*Path: C:\PHP\8.2.0*' }
    }

    It "Should display current PHP version and extensions when version is not set" {
        Mock Get-PHPStatus {
            return @(
                @{ name = 'Xdebug'; text = 'Not Found'; color = 'DarkGray' },
                @{ name = 'Zend Opcache'; text = 'Not Found'; color = 'DarkGray' }
            )
        }
        Mock Get-CurrentPHPVersion { return @{
                version   = '8.2.0'
                arch      = 'x64'
                buildType = 'TS'
                path      = 'C:\PHP\8.2.0'
            } }

        $result = Invoke-Current

        $result | Should -Be 0
        Should -Invoke Get-CurrentPHPVersion -Times 1
        Should -Invoke Show-Message -ParameterFilter { $message -like '*Running version: PHP 8.2.0*' }
        Should -Invoke Write-White -ParameterFilter { $message -like '*xdebug*' }
        Should -Invoke Write-White -ParameterFilter { $message -like '*opcache*' }
        Should -Invoke Show-Message -ParameterFilter { $message -like '*Path: C:\PHP\8.2.0*' }
    }

    It "Should return -1 when no PHP version is set" {
        Mock Get-CurrentPHPVersion { return @{ version = $null; status = $null; path = $null } }

        $result = Invoke-Current
        $result | Should -Be -1

        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*No PHP version is currently set*' }
    }

    It "Should handle missing status information" {
        Mock Get-PHPStatus { return $null }
        Mock Get-CurrentPHPVersion { return @{ version = '8.2.0'; status = $null; path = 'C:\PHP\8.2.0' } }

        $result = Invoke-Current
        $result | Should -Be -1

        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*No status information available*' }
    }
}

Describe "Invoke-List" {
    BeforeEach {
        Mock Get-AvailablePHPVersions { return 0 }
        Mock Show-InstalledPHPVersions { return 0 }
    }

    It "Should call Update-InstalledPHPVersionsCache and show success message" {
        Mock Update-InstalledPHPVersionsCache { return 0 }

        $result = Invoke-List -arguments @('--update')

        $result | Should -Be 0
        Should -Invoke Show-LabelledSuccess -ParameterFilter { $message -like '*Installed PHP versions cache updated successfully*' }
        Should -Invoke Update-InstalledPHPVersionsCache -Times 1
        Should -Invoke Get-AvailablePHPVersions -Times 0
        Should -Invoke Show-InstalledPHPVersions -Times 0
    }

    It "Should call Update-InstalledPHPVersionsCache and show error message" {
        Mock Update-InstalledPHPVersionsCache { return -1 }

        $result = Invoke-List -arguments @('--update')

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -ParameterFilter { $message -like '*Failed to update the installed PHP versions cache*' }
        Should -Invoke Update-InstalledPHPVersionsCache -Times 1
        Should -Invoke Get-AvailablePHPVersions -Times 0
        Should -Invoke Show-InstalledPHPVersions -Times 0
    }

    It "Should call Get-AvailablePHPVersions when 'available' argument is provided" {
        $arguments = @("available")

        $result = Invoke-List -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Get-AvailablePHPVersions -Times 1
        Should -Invoke Show-InstalledPHPVersions -Times 0
    }

    It "Should call Show-InstalledPHPVersions when no 'available' argument" {
        $arguments = @()

        $result = Invoke-List -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Show-InstalledPHPVersions -Times 1
        Should -Invoke Get-AvailablePHPVersions -Times 0
    }

    It "Should reject conflicting architecture options" {
        $result = Invoke-List -arguments @('x86', 'x64')

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Conflicting architecture options*' }
        Should -Invoke Show-InstalledPHPVersions -Times 0
        Should -Invoke Get-AvailablePHPVersions -Times 0
    }

    It "Should reject conflicting build type options" {
        $result = Invoke-List -arguments @('ts', 'nts')

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Conflicting build type options*' }
    }

    It "Should reject conflicting source options" {
        $result = Invoke-List -arguments @('available', '--source=releases', '--source=archives')

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Conflicting source options*' }
    }

    It "Should reject invalid source option" {
        $result = Invoke-List -arguments @('available', '--source=nightly')

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like "*Invalid source 'nightly'*" }
        Should -Invoke Get-AvailablePHPVersions -Times 0
    }

    It "Should reject positional source option" {
        $result = Invoke-List -arguments @('available', 'releases')

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like "*Use '--source=releases'*" }
        Should -Invoke Get-AvailablePHPVersions -Times 0
    }

    It "Should reject source option without 'available'" {
        $result = Invoke-List -arguments @('--source=releases')

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like "*'--source=releases' can only be used together with 'available'*" }
        Should -Invoke Show-InstalledPHPVersions -Times 0
        Should -Invoke Get-AvailablePHPVersions -Times 0
    }

    It "Should pass source to Get-AvailablePHPVersions when 'available' is provided" {
        $result = Invoke-List -arguments @('available', '--source=archives')

        $result | Should -Be 0
        Should -Invoke Get-AvailablePHPVersions -Times 1 -ParameterFilter { $source -eq 'archives' }
        Should -Invoke Show-InstalledPHPVersions -Times 0
    }
}

Describe "Invoke-Install" {
    BeforeEach {
        Mock Install-PHP { return 0 }
    }

    It "Should return -1 when no version is provided" {
        $arguments = @()

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be -1

        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Please provide a PHP version to install*' }
    }

    It "Should install PHP with basic parameters" {
        $arguments = @('8.2.0')

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Install-PHP -Times 1 -ParameterFilter {
            $version -eq '8.2.0'
        }
    }

    It "Should reject conflicting architecture options without installing PHP" {
        $result = Invoke-Install -arguments @('8.2.0', 'x86', 'x64')

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Conflicting architecture options*' }
        Should -Invoke Install-PHP -Times 0
    }

    It "Should reject conflicting build type options without installing PHP" {
        $result = Invoke-Install -arguments @('8.2.0', 'ts', 'nts')

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Conflicting build type options*' }
        Should -Invoke Install-PHP -Times 0
    }

    It "Should install detected PHP version from the project" {
        Mock Select-PHPVersionAutomatically { return @{ code = -1; version = '8.1' } }

        $arguments = @('auto')
        $result = Invoke-Install -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Install-PHP -Times 1 -ParameterFilter {
            $version -eq '8.1'
        }
    }

    It "Should return -1 when version is null" {
        $arguments = @('auto')
        Mock Select-PHPVersionAutomatically { return @{ code = 0; version = $null } }

        $result = Invoke-Install -arguments $arguments

        $result | Should -Be -1
    }

    It "Should return -1 when detected PHP version is already installed" {
        $arguments = @('auto')
        Mock Select-PHPVersionAutomatically { return @{ code = 0; version = '8.2' } }

        $result = Invoke-Install -arguments $arguments

        $result | Should -Be -1
    }

    It "Should install latest PHP version when 'latest' argument is provided" {
        $arguments = @('latest')
        Mock Get-LatestPHPVersion { return @{version = '8.6.0' } }

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Install-PHP -Times 1 -ParameterFilter {
            $version -eq '8.6.0'
        }
    }

    It "Should return -1 when no latest PHP version was found" {
        $arguments = @('latest')
        Mock Get-LatestPHPVersion { return $null }

        $result = Invoke-Install -arguments $arguments

        $result | Should -Be -1
    }

    It "Should resturn -1 when version property is null and displays a warning message" {
        $arguments = @('latest')
        Mock Get-LatestPHPVersion { return @{version = $null } }

        $result = Invoke-Install -arguments $arguments

        $result | Should -Be -1
        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Please provide a PHP version to install*' }
    }

    It "Should return -1 when detected PHP version is already installed" {
        Mock Select-PHPVersionAutomatically { return @{ code = 0; version = '8.2' } }

        $arguments = @('auto')
        $result = Invoke-Install -arguments $arguments

        $result | Should -Be -1
    }

    It "Should install multiple PHP versions when multiple versions are provided" {
        $arguments = @('8.2.0', '8.3.0', '8.1.0')
        Mock Install-PHP { return 0 }

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Install-PHP -Times 3
    }

    It "Should install each version with correct parameters when multiple versions are provided" {
        $arguments = @('8.2.0', '8.3.0')
        Mock Install-PHP { return 0 }

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Install-PHP -Times 1 -ParameterFilter { $version -eq '8.2.0' }
        Should -Invoke Install-PHP -Times 1 -ParameterFilter { $version -eq '8.3.0' }
    }

    It "Should return -1 when any version installation fails in multiple versions" {
        $arguments = @('8.2.0', '8.3.0')
        Mock Install-PHP { return 0 }
        Mock Install-PHP { return -1 } -ParameterFilter { $version -eq '8.3.0' }

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be -1
    }

    It "Should continue installing remaining versions even if one fails" {
        $arguments = @('8.2.0', '8.3.0', '8.1.0')
        Mock Install-PHP { return 0 }
        Mock Install-PHP { return -1 } -ParameterFilter { $version -eq '8.3.0' }

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be -1

        Should -Invoke Install-PHP -Times 3
    }

    It "Should handle multiple versions with arch and buildType flags" {
        $arguments = @('8.2.0', '8.3.0', 'x64', 'ts')
        Mock Install-PHP { return 0 }

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Install-PHP -Times 2 -ParameterFilter { $arch -eq 'x64' -and $buildType -eq 'ts' }
    }

    It "Should filter out non-version arguments when installing multiple versions" {
        $arguments = @('8.2.0', '--flag', '8.3.0', '--another-flag')
        Mock Install-PHP { return 0 }

        $result = Invoke-Install -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Install-PHP -Times 2
    }
}

Describe "Invoke-Use" {
    BeforeEach {
        Mock Select-PHPVersionAutomatically { return @{ code = 0; version = '8.2.0' } }
        Mock Update-PHPVersion { return 0 }
    }

    It "Should return -1 when no version is provided" {
        $arguments = @()

        $result = Invoke-Use -arguments $arguments
        $result | Should -Be -1

        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Please provide a PHP version to use*' }
    }

    It "Should use specific PHP version" {
        $arguments = @('8.2.0')

        $result = Invoke-Use -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Update-PHPVersion -Times 1 -ParameterFilter {
            $version -eq '8.2.0'
        }
    }

    It "Should handle 'auto' version selection successfully" {
        $arguments = @('auto')

        $result = Invoke-Use -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Select-PHPVersionAutomatically -Times 1
        Should -Invoke Update-PHPVersion -Times 1 -ParameterFilter { $version -eq '8.2.0' }
    }

    It "Should return -1 when auto-selection fails" {
        Mock Select-PHPVersionAutomatically { return @{ code = -1; message = 'Auto selection failed'; color = 'DarkYellow' } }
        $arguments = @('auto')

        $result = Invoke-Use -arguments $arguments
        $result | Should -Be -1

        Should -Invoke Select-PHPVersionAutomatically -Times 1
        Should -Invoke Update-PHPVersion -Times 0
    }

    It "Should return -1 when version is not installed" {
        $arguments = @('auto')
        Mock Select-PHPVersionAutomatically { return @{ code = -1; version = '8.1' } }

        $result = Invoke-Use -arguments $arguments

        $result | Should -Be -1
    }
}

Describe "Invoke-Uninstall" {
    BeforeEach {
        Mock Uninstall-PHP { return 0 }
    }

    It "Should return -1 when no version is provided" {
        $result = Invoke-Uninstall -arguments @()
        $result | Should -Be -1

        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like '*Please provide a PHP version to uninstall*' }
    }

    It "Should uninstall PHP version without skipConfirmation by default" {
        $result = Invoke-Uninstall -arguments @('8.2.0')
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Exactly 1 -ParameterFilter {
            $version -eq '8.2.0' -and $skipConfirmation -eq $false
        }
    }

    It "Should pass skipConfirmation true when -y flag is provided" {
        $result = Invoke-Uninstall -arguments @('8.2.0', '-y')
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Exactly 1 -ParameterFilter {
            $version -eq '8.2.0' -and $skipConfirmation -eq $true
        }
    }

    It "Should pass skipConfirmation true when --yes flag is provided" {
        $result = Invoke-Uninstall -arguments @('8.2.0', '--yes')
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Exactly 1 -ParameterFilter {
            $version -eq '8.2.0' -and $skipConfirmation -eq $true
        }
    }

    It "Should pass skipConfirmation false when no flag is provided" {
        $result = Invoke-Uninstall -arguments @('8.2.0')
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Exactly 1 -ParameterFilter {
            $version -eq '8.2.0' -and $skipConfirmation -eq $false
        }
    }

    It "Should ignore unrecognized flags and not set skipConfirmation" {
        $result = Invoke-Uninstall -arguments @('8.2.0', '--force')
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Exactly 1 -ParameterFilter {
            $version -eq '8.2.0' -and $skipConfirmation -eq $false
        }
    }

    It "Should uninstall multiple PHP versions when multiple versions are provided" {
        $arguments = @('8.2.0', '8.3.0', '8.1.0')
        Mock Uninstall-PHP { return 0 }

        $result = Invoke-Uninstall -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Times 3
    }

    It "Should uninstall each version with correct parameters when multiple versions are provided" {
        $arguments = @('8.2.0', '8.3.0')
        Mock Uninstall-PHP { return 0 }

        $result = Invoke-Uninstall -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Times 1 -ParameterFilter { $version -eq '8.2.0' }
        Should -Invoke Uninstall-PHP -Times 1 -ParameterFilter { $version -eq '8.3.0' }
    }

    It "Should return -1 when any version uninstall fails in multiple versions" {
        $arguments = @('8.2.0', '8.3.0')
        Mock Uninstall-PHP { return 0 }
        Mock Uninstall-PHP { return -1 } -ParameterFilter { $version -eq '8.3.0' }

        $result = Invoke-Uninstall -arguments $arguments
        $result | Should -Be -1
    }

    It "Should continue uninstalling remaining versions even if one fails" {
        $arguments = @('8.2.0', '8.3.0', '8.1.0')
        Mock Uninstall-PHP { return 0 }
        Mock Uninstall-PHP { return -1 } -ParameterFilter { $version -eq '8.3.0' }

        $result = Invoke-Uninstall -arguments $arguments
        $result | Should -Be -1

        Should -Invoke Uninstall-PHP -Times 3
    }

    It "Should pass skipConfirmation true to all versions when -y flag is provided with multiple versions" {
        $arguments = @('8.2.0', '8.3.0', '-y')
        Mock Uninstall-PHP { return 0 }

        $result = Invoke-Uninstall -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Times 2 -ParameterFilter { $skipConfirmation -eq $true }
    }

    It "Should pass skipConfirmation true to all versions when --yes flag is provided with multiple versions" {
        $arguments = @('8.2.0', '8.3.0', '--yes')
        Mock Uninstall-PHP { return 0 }

        $result = Invoke-Uninstall -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Times 2 -ParameterFilter { $skipConfirmation -eq $true }
    }

    It "Should filter out non-version arguments when uninstalling multiple versions" {
        $arguments = @('8.2.0', '--flag', '8.3.0', '--another-flag')
        Mock Uninstall-PHP { return 0 }

        $result = Invoke-Uninstall -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Times 2
    }

    It "Should handle mixed version and flag arguments correctly" {
        $arguments = @('8.2.0', '-y', '8.3.0', '--force')
        Mock Uninstall-PHP { return 0 }

        $result = Invoke-Uninstall -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Uninstall-PHP -Times 2 -ParameterFilter { $skipConfirmation -eq $true }
    }
}

Describe "Invoke-Ini" {
    BeforeEach {
        Mock Invoke-IniAction { return 0 }
    }

    It "Should return -1 when no action is provided" {
        $arguments = @()

        $result = Invoke-Ini -arguments $arguments
        $result | Should -Be -1

        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like "*Please specify an action for 'pvm ini'*" }
    }

    It "Should call Invoke-IniAction with correct parameters for single action" {
        $arguments = @('set')

        $result = Invoke-Ini -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Invoke-IniAction -Times 1 -ParameterFilter {
            $action -eq 'set' -and
            $params.Count -eq 0
        }
    }

    It "Should call Invoke-IniAction with remaining arguments" {
        $arguments = @('set', 'memory_limit', '256M')

        $result = Invoke-Ini -arguments $arguments
        $result | Should -Be 0

        Should -Invoke Invoke-IniAction -Times 1 -ParameterFilter {
            $action -eq 'set' -and
            $params.Count -eq 2 -and
            $params[0] -eq 'memory_limit' -and
            $params[1] -eq '256M'
        }
    }

    It "Should handle different actions correctly" {
        $testActions = @('get', 'enable', 'disable', 'restore')

        foreach ($testAction in $testActions) {
            $arguments = @($testAction, 'param1', 'param2')

            $result = Invoke-Ini -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Invoke-IniAction -ParameterFilter { $action -eq $testAction }
        }
    }
}

Describe "Invoke-Profile" {
    BeforeEach {
        Mock Save-PHPProfile { return 0 }
        Mock Use-PHPProfile { return 0 }
        Mock Show-PHPProfiles { return 0 }
        Mock Show-PHPProfile { return 0 }
        Mock Remove-PHPProfile { return 0 }
        Mock Clear-PHPProfiles { return 0 }
        Mock Export-PHPProfile { return 0 }
        Mock Import-PHPProfile { return 0 }
    }

    Context "No action provided" {
        It "Should return -1 when no action is provided" {
            $arguments = @()

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like "*Please specify an action for 'pvm profile'*"
            }
        }
    }

    Context "Save action" {
        It "Should return -1 when save action has no profile name" {
            $arguments = @("save")

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Please provide a profile name: pvm profile save*'
            }
        }

        It "Should save profile with name only" {
            $arguments = @('save', 'myprofile')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Save-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile' -and $description -eq $null
            }
        }

        It "Should save profile with name and description" {
            $arguments = @('save', 'myprofile', 'This', 'is', 'my', 'description')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Save-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile' -and
                $description -eq 'This is my description'
            }
        }
    }

    Context "Load action" {
        It "Should return -1 when load action has no profile name" {
            $arguments = @('load')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Please provide a profile name: pvm profile load*'
            }
        }

        It "Should load profile with provided name" {
            $arguments = @('load', 'myprofile')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Use-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile'
            }
        }

        It "Should take first and ignore extra arguments" {
            $arguments = @('load', 'myprofile', 'to-be-ignored')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Use-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile'
            }
        }
    }

    Context "List action" {
        It "Should list profiles without additional arguments" {
            $arguments = @('list')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Show-PHPProfiles -Times 1
        }
    }

    Context "Show action" {
        It "Should return -1 when show action has no profile name" {
            $arguments = @('show')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Please provide a profile name: pvm profile show*'
            }
        }

        It "Should show profile with provided name" {
            $arguments = @('show', 'myprofile')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Show-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile'
            }
        }

        It "Should take first and ignore extra arguments" {
            $arguments = @('show', 'myprofile', 'to-be-ignored')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Show-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile'
            }
        }
    }

    Context "Delete action" {
        It "Should return -1 when delete action has no profile name" {
            $arguments = @('delete')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Please provide a profile name: pvm profile delete*'
            }
        }

        It "Should delete profile with provided name" {
            $arguments = @('delete', 'myprofile')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Remove-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile'
            }
        }

        It "Should take first and ignore extra arguments" {
            $arguments = @('delete', 'myprofile', 'to-be-ignored')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Remove-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile'
            }
        }

        It "Should delete profile with provided name and skip confirmation" {
            $arguments = @('delete', 'myprofile', '-y')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Remove-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile' -and $skipConfirmation -eq $true
            }
        }
    }

    Context "Clear action" {
        It "Should clear all profiles files" {
            $arguments = @('clear')

            $result = Invoke-Profile -arguments $arguments

            $result | Should -Be 0
            Should -Invoke Clear-PHPProfiles -Times 1
        }

        It "Should clear all profiles files and skip confirmation" {
            $arguments = @('clear', '-y')

            $result = Invoke-Profile -arguments $arguments

            $result | Should -Be 0
            Should -Invoke Clear-PHPProfiles -Times 1
        }

        It "Should clear all profiles files and skip confirmation using --yes" {
            $arguments = @('clear', '--yes')

            $result = Invoke-Profile -arguments $arguments

            $result | Should -Be 0
            Should -Invoke Clear-PHPProfiles -Times 1
        }
    }

    Context "Export action" {
        It "Should return -1 when export action has no profile name" {
            $arguments = @('export')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Please provide a profile name: pvm profile export*'
            }
        }

        It "Should export profile with name only" {
            $arguments = @('export', 'myprofile')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Export-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile' -and $exportPath -eq $null
            }
        }

        It "Should export profile with name and path" {
            $arguments = @('export', 'myprofile', 'C:\exports\profile.json')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Export-PHPProfile -Times 1 -ParameterFilter {
                $profileName -eq 'myprofile' -and
                $exportPath -eq 'C:\exports\profile.json'
            }
        }
    }

    Context "Import action" {
        It "Should return -1 when import action has no file path" {
            $arguments = @('import')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Please provide a file path: pvm profile import*'
            }
        }

        It "Should import profile from file path only" {
            $arguments = @('import', 'C:\profiles\export.json')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Import-PHPProfile -Times 1 -ParameterFilter {
                $importPath -eq 'C:\profiles\export.json' -and $profileName -eq $null
            }
        }

        It "Should import profile from file path with custom name" {
            $arguments = @('import', 'C:\profiles\export.json', 'myimported')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Import-PHPProfile -Times 1 -ParameterFilter {
                $importPath -eq 'C:\profiles\export.json' -and
                $profileName -eq 'myimported'
            }
        }
    }

    Context "Unknown action" {
        It "Should return -1 for unknown action" {
            $arguments = @('unknown')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledError -ParameterFilter {
                $message -like "*Unknown action 'unknown'*"
            }
        }

        It "Should handle case-insensitive action names" {
            $arguments = @('SAVE', 'testprofile')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Save-PHPProfile -Times 1
        }
    }

    Context "Action success and failure returns" {
        It "Should return 0 when Save-PHPProfile succeeds" {
            Mock Save-PHPProfile { return 0 }
            $arguments = @('save', 'test')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0
        }

        It "Should return -1 when Use-PHPProfile fails" {
            Mock Use-PHPProfile { return -1 }
            $arguments = @('load', 'test')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1
        }

        It "Should return action result code from any profile action" {
            Mock Remove-PHPProfile { return 5 }
            $arguments = @('delete', 'test')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 5
        }
    }
}

Describe "Invoke-Cert" {
    BeforeEach {
        Mock Update-PHPCertificateBundle { return 0 }
        Mock New-LocalPHPCertificate { return 0 }
    }

    It "Warns and returns -1 when no action is provided" {
        $code = Invoke-Cert -arguments @()
        $code | Should -Be -1

        Should -Invoke Show-LabelledWarning -ParameterFilter { $message -like "*Please specify 'bundle' or 'local'*" }
        Should -Invoke Update-PHPCertificateBundle -Times 0
        Should -Invoke New-LocalPHPCertificate -Times 0
    }

    It "Dispatches the bundle action" {
        $code = Invoke-Cert -arguments @('bundle')
        $code | Should -Be 0

        Should -Invoke Update-PHPCertificateBundle -Times 1
        Should -Invoke New-LocalPHPCertificate -Times 0
    }

    It "Handles case-insensitive action names" {
        $code = Invoke-Cert -arguments @('BUNDLE')
        $code | Should -Be 0
        $code = Invoke-Cert -arguments @('LOCAL')
        $code | Should -Be 0

        Should -Invoke Update-PHPCertificateBundle -Times 1
        Should -Invoke New-LocalPHPCertificate -Times 1
    }

    It "Returns the result code of Update-PHPCertificateBundle" {
        Mock Update-PHPCertificateBundle { return -1 }

        $code = Invoke-Cert -arguments @('bundle')
        $code | Should -Be -1
    }

    It "Rejects additional arguments for the bundle action" {
        $code = Invoke-Cert -arguments @('bundle', 'extra')
        $code | Should -Be -1

        Should -Invoke Show-LabelledError -ParameterFilter { $message -like "*does not accept additional arguments*" }
        Should -Invoke Update-PHPCertificateBundle -Times 0
    }

    It "Dispatches the local action with localhost by default" {
        $code = Invoke-Cert -arguments @('local')
        $code | Should -Be 0

        Should -Invoke New-LocalPHPCertificate -Times 1 -ParameterFilter { $hostName -eq 'localhost' }
        Should -Invoke Update-PHPCertificateBundle -Times 0
    }

    It "Dispatches the local action with the provided hostname" {
        $code = Invoke-Cert -arguments @('local', 'myapp.test')
        $code | Should -Be 0

        Should -Invoke New-LocalPHPCertificate -Times 1 -ParameterFilter { $hostName -eq 'myapp.test' }
    }

    It "Returns the result code of New-LocalPHPCertificate" {
        Mock New-LocalPHPCertificate { return -1 }

        $code = Invoke-Cert -arguments @('local', 'myapp.test')
        $code | Should -Be -1
    }

    It "Rejects too many arguments for the local action" {
        $code = Invoke-Cert -arguments @('local', 'myapp.test', 'extra')
        $code | Should -Be -1

        Should -Invoke Show-LabelledError -ParameterFilter { $message -like "*Usage: pvm cert local*" }
        Should -Invoke New-LocalPHPCertificate -Times 0
    }

    It "Rejects unknown actions" {
        $code = Invoke-Cert -arguments @('unknown')
        $code | Should -Be -1

        Should -Invoke Show-LabelledError -ParameterFilter { $message -like "*Unknown certificate action 'unknown'*" }
        Should -Invoke Update-PHPCertificateBundle -Times 0
        Should -Invoke New-LocalPHPCertificate -Times 0
    }
}

Describe "Invoke-Info" {
    BeforeEach {
        $Global:PVMConfig.version = '2.6'
        $Global:PVMConfig.env = @{
            CACHE_MAX_HOURS      = 168
            MIN_PAD_RIGHT_LENGTH = 2
            PHP_CURRENT_VERSION_PATH = 'C:\pvm'
        }
        Mock Get-ProfileFiles {
            @('profile1.json', 'profile2.json')
        }
        Mock Get-CacheFiles {
            @('cache1.json')
        }
        Mock Test-CanUseCache { return $false }
        Mock Get-InstalledPHPVersionsFromDisk {
            @(
                @{ version = '8.2' }
                @{ version = '8.3' }
            )
        }
    }

    Context "Default output" {
        BeforeEach {
            Mock Get-CurrentPHPVersion {
                return @{
                    version   = '8.3.28'
                    arch      = 'x64'
                    buildType = 'TS'
                    path      = 'C:\pvm\storage\php\8.3.28'
                }
            }
        }

        It "Returns 0" {
            $code = Invoke-Info -arguments @()
            $code | Should -Be 0
        }

        It "Displays status section" {
            $null = Invoke-Info -arguments @()

            Should -Invoke Show-Info -ParameterFilter {
                $message -like '*PVM status*'
            }
        }

        It "Does not display verbose sections" {
            $null = Invoke-Info -arguments @()

            Should -Not -Invoke Show-Info -ParameterFilter {
                $message -like '*PVM paths*'
            }
        }
    }

    Context "When no PHP version is active" {
        BeforeEach {
            Mock Get-CurrentPHPVersion { return $null }
        }

        It "Returns 0" {
            $code = Invoke-Info -arguments @()

            $code | Should -Be 0
        }

        It "Completes successfully" {
            { Invoke-Info -arguments @() } | Should -Not -Throw
        }
    }

    Context "Verbose output" {
        BeforeEach {
            Mock Get-CurrentPHPVersion {
                return @{
                    version   = '8.3.28'
                    arch      = 'x64'
                    buildType = 'TS'
                    path      = 'C:\pvm\storage\php\8.3.28'
                }
            }
        }

        It "Displays environment paths section" {
            $null = Invoke-Info -arguments @('--verbose')

            Should -Invoke Show-Info -ParameterFilter {
                $message -like '*PVM paths*'
            }
        }

        It "Displays environment paths section" {
            $null = Invoke-Info -arguments @('--verbose')

            Should -Invoke Show-Info -ParameterFilter {
                $message -like '*PVM environment variables*'
            }
        }

        It "Returns 0" {
            $code = Invoke-Info -arguments @('--verbose')

            $code | Should -Be 0
        }
    }
}

Describe "Invoke-Aliases" {
    It "Should return -1 when no aliases are found" {
        Mock Get-Aliases { return @{} }

        $result = Invoke-Aliases

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -ParameterFilter { $message -like '*No aliases found.*' }
    }

    It "Should return 0 when aliases are found" {
        Mock Get-Aliases { return @{ 'alias1' = 'command1'; 'alias2' = 'command2' } }

        $result = Invoke-Aliases

        $result | Should -Be 0
        Should -Invoke Show-Message -Times 2
    }
}

Describe "Invoke-Log" {
    BeforeAll {
        $Global:PVMConfig.env.DEFAULT_LOG_PAGE_SIZE = 5
        Mock Show-Log { return 0 }
    }

    It "Should return -1 when clearing fails" {
        Mock Get-ContentWrapper { return 'some log content' }
        Mock Clear-ContentWrapper { return -1 }

        $code = Invoke-Log -arguments @('--clear', '-y')

        $code | Should -Be -1
        Should -Invoke Show-LabelledError -ParameterFilter { $message -like "*Failed to clean log file! Here is the path to do it manually, '$($Global:PVMConfig.paths.files.logError)'*" }
    }

    It "Should skip confirmation and clear log file" {
        Mock Get-ContentWrapper { return 'some log content' }
        Mock Clear-ContentWrapper { return 0 }

        $code = Invoke-Log -arguments @('--clear', '-y')

        $code | Should -Be 0

        Should -Invoke Clear-ContentWrapper -Exactly 1
        Should -Invoke Show-LabelledSuccess -Exactly 1
    }

    It "Should prompt for confirmation and cancel log clearing when user responds with 'n'" {
        Mock Get-ContentWrapper { return 'some log content' }
        Mock Read-HostLabelled { return 'n' }

        $code = Invoke-Log -arguments @('--clear')

        $code | Should -Be -1

        Should -Invoke Read-HostLabelled -ParameterFilter { $prompt -like '*Are you sure you want to clear the log?*' }
        Should -Invoke Write-Gray -ParameterFilter { $message -like '*Log clearing cancelled*' }
    }

    It "Should prompt for confirmation and proceed with log clearing when user responds with 'y'" {
        Mock Get-ContentWrapper { return 'some log content' }
        Mock Clear-ContentWrapper { return 0 }
        Mock Read-HostLabelled { return 'y' }

        $code = Invoke-Log -arguments @('--clear')

        $code | Should -Be 0
        Should -Invoke Clear-ContentWrapper -Exactly 1
        Should -Invoke Show-LabelledSuccess -Exactly 1
    }

    It "Should not clear log when it's empty" {
        Mock Get-ContentWrapper { return $null }
        Mock Clear-ContentWrapper { return 0 }

        $code = Invoke-Log -arguments @('--clear')

        $code | Should -Be 0
        Should -Invoke Show-LabelledSuccess -ParameterFilter { $message -like '*Log already cleared*' }
        Should -Invoke Clear-ContentWrapper -Exactly 0
    }

    It "Calls Show-Log with provided --pageSize argument" {
        $arguments = @('--pageSize=5')
        $code = Invoke-Log -arguments $arguments

        $code | Should -Be 0
        Should -Invoke Show-Log -Exactly 1 -ParameterFilter { $pageSize -eq '5' }
    }

    It "Calls Show-Log with default page size when no argument is given" {
        $arguments = @()
        $code = Invoke-Log -arguments $arguments

        $code | Should -Be 0
        Should -Invoke Show-Log -Exactly 1 -ParameterFilter { $pageSize -eq 5 }
    }

    It "Passes return code from Show-Log back to caller" {
        Mock Show-Log { return 0 }
        $code = Invoke-Log -arguments @('--pageSize=2')
        $code | Should -Be 0

        Mock Show-Log { return -1 }
        $code = Invoke-Log -arguments @('--pageSize=2')
        $code | Should -Be -1
    }
}

Describe "Invoke-Repair" {
    BeforeAll {
        Mock Wait-ForEnvEdit { }
    }

    It "Should return 0 when all actions succeed" {
        Mock New-EnvFile { return 0 }
        Mock Initialize-EnvironmentDirectoriesAndFiles { return 0 }

        $result = Invoke-Repair
        $result | Should -Be 0
        Should -Invoke Initialize-EnvironmentDirectoriesAndFiles -Times 1
    }

    It "Should return -1 when Initialize-EnvironmentDirectoriesAndFiles fails" {
        Mock Initialize-EnvironmentDirectoriesAndFiles { return -1 }
        Mock New-EnvFile { return 0 }

        $result = Invoke-Repair
        $result | Should -Be -1
        Should -Invoke Initialize-EnvironmentDirectoriesAndFiles -Times 1
        Should -Invoke New-EnvFile -Times 1
    }

    It "Should return -1 when New-EnvFile fails" {
        Mock Initialize-EnvironmentDirectoriesAndFiles { return 0 }
        Mock New-EnvFile { return -1 }

        $result = Invoke-Repair
        $result | Should -Be -1
        Should -Invoke Initialize-EnvironmentDirectoriesAndFiles -Times 1
        Should -Invoke New-EnvFile -Times 1
    }

    It "Should pause for env edit after creating env file" {
        Mock Initialize-EnvironmentDirectoriesAndFiles { return 0 }
        Mock New-EnvFile { return 0 }
        Mock Wait-ForEnvEdit { }

        $result = Invoke-Repair
        $result | Should -Be 0
        Should -Invoke Initialize-EnvironmentDirectoriesAndFiles -Times 1
        Should -Invoke New-EnvFile -Times 1
        Should -Invoke Wait-ForEnvEdit -Times 1
    }
}

Describe "Invoke-Cache" {
    BeforeEach {
        Mock Show-CacheFiles { return 0 }
        Mock Show-CachedData { return 0 }
        Mock Remove-CacheFile { return 0 }
        Mock Clear-CacheFiles { return 0 }
    }

    Context "No action provided" {
        It "Should return -1 when no action is provided" {
            $arguments = @()

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like "*Please specify an action for 'pvm cache'*"
            }
        }
    }

    Context "List action" {
        It "Should list cache names without additional arguments" {
            $arguments = @('list')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Show-CacheFiles -Times 1
        }
    }

    Context "Show action" {
        It "Should return -1 when show action has no cache name" {
            $arguments = @('show')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Please provide a cache name: pvm cache show*'
            }
        }

        It "Should show cache with provided name" {
            $arguments = @('show', 'available_versions')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Show-CachedData -Times 1 -ParameterFilter {
                $cacheName -eq 'available_versions'
            }
        }

        It "Should take first and ignore extra arguments" {
            $arguments = @('show', 'available_versions', 'to-be-ignored')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Show-CachedData -Times 1 -ParameterFilter {
                $cacheName -eq 'available_versions'
            }
        }
    }

    Context "Delete action" {
        It "Should return -1 when delete action has no cache name" {
            $arguments = @('delete')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Please provide a cache name: pvm cache delete*'
            }
        }

        It "Should delete cache with provided name" {
            $arguments = @('delete', 'available_versions')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Remove-CacheFile -Times 1 -ParameterFilter {
                $cacheName -eq 'available_versions'
            }
        }

        It "Should take first and ignore extra arguments" {
            $arguments = @('delete', 'available_versions', 'to-be-ignored')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Remove-CacheFile -Times 1 -ParameterFilter {
                $cacheName -eq 'available_versions'
            }
        }

        It "Should delete profile with provided name and skip confirmation" {
            $arguments = @('delete', 'available_versions', '-y')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Remove-CacheFile -Times 1 -ParameterFilter {
                $cacheName -eq 'available_versions' -and $skipConfirmation -eq $true
            }
        }
    }

    Context "Clear action" {
        It "Should clear all cache files" {
            $arguments = @('clear')

            $result = Invoke-Cache -arguments $arguments

            $result | Should -Be 0
            Should -Invoke Clear-CacheFiles -Times 1
        }

        It "Should clear all cache files and skip confirmation" {
            $arguments = @('clear', '-y')

            $result = Invoke-Cache -arguments $arguments

            $result | Should -Be 0
            Should -Invoke Clear-CacheFiles -Times 1
        }

        It "Should clear all cache files and skip confirmation using --yes" {
            $arguments = @('clear', '--yes')

            $result = Invoke-Cache -arguments $arguments

            $result | Should -Be 0
            Should -Invoke Clear-CacheFiles -Times 1
        }
    }

    Context "Unknown action" {
        It "Should return -1 for unknown action" {
            $arguments = @('unknown')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be -1

            Should -Invoke Show-LabelledError -ParameterFilter {
                $message -like "*Unknown action 'unknown'*"
            }
        }

        It "Should handle case-insensitive action names" {
            $arguments = @('LIST', 'testcache')

            $result = Invoke-Cache -arguments $arguments
            $result | Should -Be 0

            Should -Invoke Show-CacheFiles -Times 1
        }
    }

    Context "Action success and failure returns" {
        It "Should return 0 when Save-PHPProfile succeeds" {
            Mock Save-PHPProfile { return 0 }
            $arguments = @('save', 'test')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 0
        }

        It "Should return -1 when Use-PHPProfile fails" {
            Mock Use-PHPProfile { return -1 }
            $arguments = @('load', 'test')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be -1
        }

        It "Should return action result code from any profile action" {
            Mock Remove-PHPProfile { return 5 }
            $arguments = @('delete', 'test')

            $result = Invoke-Profile -arguments $arguments
            $result | Should -Be 5
        }
    }
}

Describe "Invoke-Update" {
    It "Should call Update-PVM and return 0" {
        Mock Update-PVM { return @{ code = 0; message = 'Updated successfully'; status = 'success' } }

        $result = Invoke-Update -arguments @()

        $result | Should -Be 0
        Should -Invoke Update-PVM -Times 1
    }

    It "Should call Update-PVM and return -1" {
        Mock Update-PVM { return @{ code = -1; message = 'Update failed!'; status = 'error' } }

        $result = Invoke-Update -arguments @()

        $result | Should -Be -1
        Should -Invoke Update-PVM -Times 1
    }
}

Describe "Invoke-Test" {
    BeforeAll {
        Mock Initialize-Tests { return 0 }
    }

    BeforeEach {
        Mock Test-PathInvalidOrNotUnderProjectRoot { return $false }
    }

    It "Should return -1 when Test Drive is not defined" {
        Mock Test-PathInvalidOrNotUnderProjectRoot { return $true }

        $result = Invoke-Test -arguments @()

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -ParameterFilter { $message -match 'Test drive is not valid' }
    }

    It "Installs Pester module when not already installed" {
        Mock Get-Module -ParameterFilter { $ListAvailable -and $Name -eq 'Pester' } -MockWith { return $null }

        $result = Invoke-Test -arguments @()
        $result | Should -Be 0
    }

    It "Should call Run-Tests with no arguments" {
        $result = Invoke-Test -arguments @()
        $result | Should -Be 0
    }

    It "Should call Run-Tests with provided arguments" {
        $result = Invoke-Test -arguments @(
            'TestFile.ps1', 'TestFile2.ps1',
            '--coverage=80', '--verbosity=detailed', '--tag=unit', '--sort=coverage', '--exclude=TestFile3.ps1'
        )
        $result | Should -Be 0
    }

    It "Should keep grouping disabled by default" {
        Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $options }

        $result = Invoke-Test -arguments @()

        $result.groupBy | Should -BeNullOrEmpty
    }

    It "Should pass coverage grouping option to Initialize-Tests" {
        Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $options }

        $result = Invoke-Test -arguments @('--group=coverage')

        $result.groupBy | Should -Be 'coverage'
    }

    Context "Handle invalid coverage target values" {
        It "Should return -1 for over 100 coverage target" {
            $result = Invoke-Test -arguments @('TestFile.ps1', '--coverage=150')
            $result | Should -Be -1
        }

        It "Should return -1 for negative coverage value" {
            $result = Invoke-Test -arguments @('TestFile.ps1', '--coverage=-10')
            $result | Should -Be -1
        }
    }

    It "Should handle unknown flags gracefully" {
        $result = Invoke-Test -arguments @('-i', '--unknown')
        $result | Should -Be 0
    }

    Context "Pester version parsing" {
        It "Should parse --pester argument correctly" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude, $pesterVersion) return $pesterVersion }

            $result = Invoke-Test -arguments @('--pester=5.5')

            $result | Should -Be '5.5'
        }

        It "Should pass null when no --pester argument" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude, $pesterVersion) return $pesterVersion }

            $result = Invoke-Test -arguments @()

            $result | Should -Be $null
        }

        It "Should pass 'latest' when --pester=latest is specified" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude, $pesterVersion) return $pesterVersion }

            $result = Invoke-Test -arguments @('--pester=latest')

            $result | Should -Be 'latest'
        }

        It "Should pass pesterVersion to Initialize-Tests" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude, $pesterVersion) return $pesterVersion }

            $null = Invoke-Test -arguments @('--pester=5.6.0')

            Should -Invoke Initialize-Tests -ParameterFilter {
                $pesterVersion -eq '5.6.0'
            } -Times 1
        }

        It "Should pass null pesterVersion when no --pester argument" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude, $pesterVersion) return $pesterVersion }

            $null = Invoke-Test -arguments @()

            Should -Invoke Initialize-Tests -ParameterFilter {
                $pesterVersion -eq $null
            } -Times 1
        }
    }

    Context "Test argument parsing" {
        It "Should filter out --pester argument from test names" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $testsNames }

            $result = Invoke-Test -arguments @('TestFile.ps1', '--pester=5.5')

            $result | Should -Not -Contain '--pester=5.5'
        }

        It "Should parse --exclude argument correctly" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $exclude }

            $result = Invoke-Test -arguments @('--exclude=TestFile1.ps1,TestFile2.ps1')

            $result | Should -Be @('TestFile1.ps1', 'TestFile2.ps1')
        }

        It "Should parse --sort argument correctly" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $options }

            $result = Invoke-Test -arguments @('--sort=coverage')

            $result.sortBy | Should -Be 'coverage'
        }

        It "Should parse --group argument correctly" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $options }

            $result = Invoke-Test -arguments @('--group=folder')

            $result.groupBy | Should -Be 'folder'
        }

        It "Should parse --tag argument correctly" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $options }

            $result = Invoke-Test -arguments @('--tag=unit')

            $result.tag | Should -Be 'unit'
        }

        It "Should parse --coverage argument with custom target" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $options }

            $result = Invoke-Test -arguments @('--coverage=85')

            $result.coverage | Should -Be $true
            $result.target | Should -Be 85
        }

        It "Should parse --coverage argument without target (default $($Global:PVMConfig.test.coverage.default))" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $options }

            $result = Invoke-Test -arguments @('--coverage')

            $result.coverage | Should -Be $true
            $result.target | Should -Be $Global:PVMConfig.test.coverage.default
        }

        It "Should parse --verbosity argument correctly" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $options }

            $result = Invoke-Test -arguments @('--verbosity=detailed')

            $result.verbosity | Should -Be 'detailed'
        }

        It "Should filter out flag arguments from test names" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $testsNames }

            $result = Invoke-Test -arguments @('TestFile.ps1', '--unknown', '-x')

            $result | Should -Be @('TestFile.ps1')
        }

        It "Should pass non-flag arguments as test names" {
            Mock Initialize-Tests { param ($testsNames, $options, $exclude) return $testsNames }

            $result = Invoke-Test -arguments @('TestFile1.ps1', 'TestFile2.ps1')

            $result | Should -Be @('TestFile1.ps1', 'TestFile2.ps1')
        }
    }

    Context "Coverage validation" {
        It "Should return -1 when coverage target is over 100" {
            $result = Invoke-Test -arguments @('--coverage=150')

            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Invalid coverage value*'
            }
        }

        It "Should return -1 when coverage target is negative" {
            $result = Invoke-Test -arguments @('--coverage=-10')

            $result | Should -Be -1

            Should -Invoke Show-LabelledWarning -ParameterFilter {
                $message -like '*Invalid coverage value*'
            }
        }

        It "Should accept coverage target of 0" {
            Mock Initialize-Tests { return 0 }

            $result = Invoke-Test -arguments @('--coverage=0')

            $result | Should -Be 0
        }

        It "Should accept coverage target of 100" {
            Mock Initialize-Tests { return 0 }

            $result = Invoke-Test -arguments @('--coverage=100')

            $result | Should -Be 0
        }
    }

    Context "Muted validation" {
        It "Should set SOUNDS_DISABLED to true when --mute is specified" {
            Mock Initialize-Tests { return 0 }
            $Global:PVMConfig.env.SOUNDS_DISABLED = $false

            $null = Invoke-Test -arguments @('--mute')

            $Global:PVMConfig.env.SOUNDS_DISABLED | Should -Be $true
        }

        It "Should not set SOUNDS_DISABLED when --mute is not specified" {
            Mock Initialize-Tests { return 0 }
            $Global:PVMConfig.env.SOUNDS_DISABLED = $false

            $null = Invoke-Test -arguments @()

            $Global:PVMConfig.env.SOUNDS_DISABLED | Should -Be $false
        }
    }
}

Describe "Invoke-Run" {
    BeforeEach {
        Mock Test-PathInvalidOrNotUnderProjectRoot { return $false }
    }

    It "Should return -1 when Test Drive is not defined" {
        Mock Test-PathInvalidOrNotUnderProjectRoot { return $true }

        $result = Invoke-Run -arguments @()

        $result | Should -Be -1
        Should -Invoke Show-LabelledError -ParameterFilter { $message -match 'Test drive is not valid' }
    }

    It "Should shows scripts when scriptName is list and return 0" {
        Mock Invoke-RunScripts { return 0 }
        Mock Show-Scripts { }

        $result = Invoke-Run -arguments @('--list')

        $result | Should -Be 0
        Should -Invoke Show-Scripts -Times 1 -Exactly
        Should -Invoke Invoke-RunScripts -Times 0 -Exactly
    }

    It "Should call Invoke-RunScripts and return 0" {
        Mock Invoke-RunScripts { return 0 }

        $result = Invoke-Run -arguments @('script')

        $result | Should -Be 0
        Should -Invoke Invoke-RunScripts -Times 1
    }

    It "Should call Invoke-RunScripts and return -1" {
        Mock Invoke-RunScripts { return -1 }

        $result = Invoke-Run -arguments @('script')

        $result | Should -Be -1
        Should -Invoke Invoke-RunScripts -Times 1
    }

    It "Should call Invoke-RunScripts with custom files" {
        Mock Invoke-RunScripts { return 0 }

        $result = Invoke-Run -arguments @('script', 'file.ps1')

        $result | Should -Be 0
        Should -Invoke Invoke-RunScripts -Times 1 -ParameterFilter {
            $scriptName -eq 'script' -and
            $files -eq @('file.ps1')
        }
    }

    It "Should set SOUNDS_DISABLED when --mute is specified" {
        Mock Invoke-RunScripts { return 0 }
        $Global:PVMConfig.env.SOUNDS_DISABLED = $false

        $null = Invoke-Run -arguments @('script', '--mute')

        $Global:PVMConfig.env.SOUNDS_DISABLED | Should -Be $true
    }

    It "Should not set SOUNDS_DISABLED when --mute is not specified" {
        Mock Invoke-RunScripts { return 0 }
        $Global:PVMConfig.env.SOUNDS_DISABLED = $false

        $null = Invoke-Run -arguments @('script')

        $Global:PVMConfig.env.SOUNDS_DISABLED | Should -Be $false
    }

    It "Filters out script name and unknown arguments from the list of files" {
        Mock Invoke-RunScripts { return 0 }

        $null = Invoke-Run -arguments @('script', '--unknown', 'file1.ps1', 'file2.ps1')

        Should -Invoke Invoke-RunScripts -Times 1 -ParameterFilter {
            $scriptName -eq 'script' -and
            $files -join ' | ' -eq 'file1.ps1 | file2.ps1'
        }
    }
}
