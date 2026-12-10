<#
Lab 0, script 1: create the Nyota Freight users from data/roster.csv.

Dry run by default. Nothing is created until you add -Apply.
Guests are skipped here and handled in a later script.
Passwords are written to out/passwords-<timestamp>.csv. That folder is
excluded by .gitignore. Never commit it.

Usage:
  ./01-create-users.ps1            # dry run, prints what would happen
  ./01-create-users.ps1 -Apply     # creates the accounts
#>
param(
    [string]$RosterPath = "$PSScriptRoot/../data/roster.csv",
    [switch]$Apply
)

$ExpectedTenantId = "49de3933-afc6-4f9f-886a-4a6692e1e17f"
$ExpectedName     = "Nyota Freight"

Connect-MgGraph -TenantId $ExpectedTenantId `
    -Scopes "User.ReadWrite.All", "Organization.Read.All", "Domain.Read.All" -NoWelcome

# Safety check: stop unless this is the lab tenant.
$org = Get-MgOrganization
if ($org.Id -ne $ExpectedTenantId -or $org.DisplayName -ne $ExpectedName) {
    throw "Connected to '$($org.DisplayName)' ($($org.Id)). Expected '$ExpectedName'. Stopping."
}
$domain = (Get-MgDomain | Where-Object { $_.IsDefault }).Id
Write-Host "Tenant: $($org.DisplayName)  Domain: $domain  Mode: $(if ($Apply) { 'APPLY' } else { 'DRY RUN' })"

function New-LabPassword {
    $rng   = [System.Security.Cryptography.RandomNumberGenerator]
    $upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    $lower = 'abcdefghijkmnopqrstuvwxyz'
    $digit = '23456789'
    $sym   = '!@#$%^&*-_=+'
    $all   = ($upper + $lower + $digit + $sym).ToCharArray()
    $chars = @(
        $upper[$rng::GetInt32($upper.Length)],
        $lower[$rng::GetInt32($lower.Length)],
        $digit[$rng::GetInt32($digit.Length)],
        $sym[$rng::GetInt32($sym.Length)]
    )
    1..16 | ForEach-Object { $chars += $all[$rng::GetInt32($all.Length)] }
    ($chars | Sort-Object { $rng::GetInt32(1000000) }) -join ''
}

$roster = Import-Csv $RosterPath | Where-Object { $_.AccountType -ne 'Guest' }
$outDir = Join-Path $PSScriptRoot '../out'
$passwords = @()
$created = 0
$existing = 0

foreach ($r in $roster) {
    $upn = "$($r.Alias)@$domain"
    $found = Get-MgUser -Filter "userPrincipalName eq '$upn'" -ErrorAction SilentlyContinue
    if ($found) {
        Write-Host "exists        $upn"
        $existing++
        continue
    }
    if (-not $Apply) {
        Write-Host "would create  $upn  ($($r.AccountType), $($r.Department))"
        continue
    }

    $password = New-LabPassword
    # Break-glass and service accounts do not rotate on first sign-in.
    $forceChange = $r.AccountType -notin @('BreakGlass', 'Service')

    $params = @{
        AccountEnabled    = [bool]::Parse($r.AccountEnabled)
        DisplayName       = $r.DisplayName
        GivenName         = $r.GivenName
        Surname           = $r.Surname
        UserPrincipalName = $upn
        MailNickname      = $r.Alias
        Department        = $r.Department
        JobTitle          = $r.JobTitle
        City              = $r.Site
        Country           = $r.Country
        UsageLocation     = $r.UsageLocation
        EmployeeId        = $r.EmployeeId
        EmployeeType      = $r.AccountType
        PasswordProfile   = @{ Password = $password; ForceChangePasswordNextSignIn = $forceChange }
    }
    New-MgUser @params | Out-Null
    Write-Host "created       $upn"
    $created++
    $passwords += [pscustomobject]@{ UserPrincipalName = $upn; Password = $password }
}

if ($Apply -and $created -gt 0) {
    New-Item -ItemType Directory -Force $outDir | Out-Null
    $file = Join-Path $outDir ("passwords-{0:yyyyMMdd-HHmmss}.csv" -f (Get-Date))
    $passwords | Export-Csv $file -NoTypeInformation
    Write-Host "Passwords saved to $file (do not commit this file)"

    # Managers go in a second pass, once every account exists.
    Start-Sleep -Seconds 15
    foreach ($r in ($roster | Where-Object { $_.ManagerAlias })) {
        $user = Get-MgUser -Filter "userPrincipalName eq '$($r.Alias)@$domain'"
        $mgr  = Get-MgUser -Filter "userPrincipalName eq '$($r.ManagerAlias)@$domain'"
        if ($user -and $mgr) {
            Set-MgUserManagerByRef -UserId $user.Id -BodyParameter @{
                '@odata.id' = "https://graph.microsoft.com/v1.0/users/$($mgr.Id)"
            }
        }
        else {
            Write-Warning "Manager not set for $($r.Alias)"
        }
    }
}

Write-Host "Done. Created: $created  Already existed: $existing  Roster size (without guests): $($roster.Count)"
