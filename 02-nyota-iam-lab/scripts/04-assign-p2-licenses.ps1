<#
Lab 0, script 4: assign the Entra ID P2 trial licence to every user.

Run this only after the P2 trial is active. Access reviews, PIM and
entitlement management need each user in scope to hold a licence.
Guests included.

Dry run by default. Nothing changes until you add -Apply.
Safe to run again: users who already hold the licence are skipped.

Usage:
  ./04-assign-p2-licenses.ps1            # dry run
  ./04-assign-p2-licenses.ps1 -Apply
#>
param(
    [switch]$Apply
)

$ExpectedTenantId = "49de3933-afc6-4f9f-886a-4a6692e1e17f"
$ExpectedName     = "Nyota Freight"
$DefaultLocation  = "KE"   # used only for accounts with no usage location (guests)

Connect-MgGraph -TenantId $ExpectedTenantId `
    -Scopes "User.ReadWrite.All", "Organization.Read.All" -NoWelcome

# Safety check: stop unless this is the lab tenant.
$org = Get-MgOrganization
if ($org.Id -ne $ExpectedTenantId -or $org.DisplayName -ne $ExpectedName) {
    throw "Connected to '$($org.DisplayName)' ($($org.Id)). Expected '$ExpectedName'. Stopping."
}
Write-Host "Tenant: $($org.DisplayName)  Mode: $(if ($Apply) { 'APPLY' } else { 'DRY RUN' })"

$sku = Get-MgSubscribedSku | Where-Object { $_.SkuPartNumber -eq 'AAD_PREMIUM_P2' }
if (-not $sku) {
    throw "Entra ID P2 is not in this tenant. Activate the trial first, then wait a few minutes."
}
$free = $sku.PrepaidUnits.Enabled - $sku.ConsumedUnits
Write-Host "P2 licences: $($sku.PrepaidUnits.Enabled) total, $free free"

$users = Get-MgUser -All -Property Id, UserPrincipalName, UsageLocation, AssignedLicenses, UserType
$todo  = @($users | Where-Object { $_.AssignedLicenses.SkuId -notcontains $sku.SkuId })
Write-Host "Users: $($users.Count)  Already licensed: $($users.Count - $todo.Count)  To license: $($todo.Count)"

if ($todo.Count -gt $free) {
    throw "Need $($todo.Count) licences but only $free are free. Stopping."
}

$assigned = 0
foreach ($u in $todo) {
    if (-not $Apply) {
        Write-Host "would license  $($u.UserPrincipalName)  ($($u.UserType))"
        continue
    }
    if (-not $u.UsageLocation) {
        Update-MgUser -UserId $u.Id -UsageLocation $DefaultLocation
    }
    Set-MgUserLicense -UserId $u.Id -AddLicenses @(@{ SkuId = $sku.SkuId }) -RemoveLicenses @() | Out-Null
    Write-Host "licensed       $($u.UserPrincipalName)"
    $assigned++
}

Write-Host "Done. Licensed: $assigned"
