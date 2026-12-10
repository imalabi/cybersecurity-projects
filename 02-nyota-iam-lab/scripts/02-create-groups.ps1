<#
Lab 0, script 2: create the Nyota Freight security groups, owners and
memberships from data/groups.csv and data/memberships.csv.

Dry run by default. Nothing is created until you add -Apply.
Safe to run again: existing groups and memberships are skipped.
Guests and admin role assignments come in script 3.

Usage:
  ./02-create-groups.ps1            # dry run
  ./02-create-groups.ps1 -Apply     # creates groups, owners and members
#>
param(
    [string]$GroupsPath      = "$PSScriptRoot/../data/groups.csv",
    [string]$MembershipsPath = "$PSScriptRoot/../data/memberships.csv",
    [switch]$Apply
)

$ExpectedTenantId = "49de3933-afc6-4f9f-886a-4a6692e1e17f"
$ExpectedName     = "Nyota Freight"

Connect-MgGraph -TenantId $ExpectedTenantId `
    -Scopes "Group.ReadWrite.All", "GroupMember.ReadWrite.All", "User.Read.All", "Organization.Read.All", "Domain.Read.All" -NoWelcome

# Safety check: stop unless this is the lab tenant.
$org = Get-MgOrganization
if ($org.Id -ne $ExpectedTenantId -or $org.DisplayName -ne $ExpectedName) {
    throw "Connected to '$($org.DisplayName)' ($($org.Id)). Expected '$ExpectedName'. Stopping."
}
$domain = (Get-MgDomain | Where-Object { $_.IsDefault }).Id
Write-Host "Tenant: $($org.DisplayName)  Domain: $domain  Mode: $(if ($Apply) { 'APPLY' } else { 'DRY RUN' })"

# Map alias -> user id for every user in the tenant.
$userIds = @{}
Get-MgUser -All -Property Id, UserPrincipalName | ForEach-Object {
    $userIds[$_.UserPrincipalName.Split('@')[0]] = $_.Id
}

$groupDefs   = Import-Csv $GroupsPath
$memberships = Import-Csv $MembershipsPath
$groupIds    = @{}
$groupsMade  = 0

# Pass 1: groups and owners.
foreach ($g in $groupDefs) {
    $existing = Get-MgGroup -Filter "displayName eq '$($g.GroupName)'" -ErrorAction SilentlyContinue
    if ($existing) {
        Write-Host "group exists   $($g.GroupName)"
        $groupIds[$g.GroupName] = $existing.Id
        continue
    }
    if (-not $Apply) {
        $owner = if ($g.OwnerAlias) { $g.OwnerAlias } else { 'NO OWNER' }
        Write-Host "would create   $($g.GroupName)  (owner: $owner)"
        continue
    }
    $new = New-MgGroup -DisplayName $g.GroupName -Description $g.Description `
        -MailEnabled:$false -SecurityEnabled:$true -MailNickname $g.GroupName
    $groupIds[$g.GroupName] = $new.Id
    $groupsMade++
    Write-Host "group created  $($g.GroupName)"
    if ($g.OwnerAlias -and $userIds.ContainsKey($g.OwnerAlias)) {
        New-MgGroupOwnerByRef -GroupId $new.Id -BodyParameter @{
            '@odata.id' = "https://graph.microsoft.com/v1.0/users/$($userIds[$g.OwnerAlias])"
        }
    }
}

if ($Apply -and $groupsMade -gt 0) { Start-Sleep -Seconds 15 }

# Pass 2: memberships.
$added = 0
$skipped = 0
foreach ($byGroup in ($memberships | Group-Object GroupName)) {
    $name = $byGroup.Name
    if (-not $Apply) {
        Write-Host "would add      $($byGroup.Count) members to $name"
        continue
    }
    $gid = $groupIds[$name]
    $current = @(Get-MgGroupMember -GroupId $gid -All | ForEach-Object { $_.Id })
    foreach ($m in $byGroup.Group) {
        if (-not $userIds.ContainsKey($m.MemberAlias)) {
            Write-Warning "User not found yet: $($m.MemberAlias) (skipped for $name)"
            $skipped++
            continue
        }
        $uid = $userIds[$m.MemberAlias]
        if ($current -contains $uid) { continue }
        New-MgGroupMemberByRef -GroupId $gid -BodyParameter @{
            '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$uid"
        }
        $added++
    }
    Write-Host "members synced $name"
}

Write-Host "Done. Groups in CSV: $($groupDefs.Count)  Groups created: $groupsMade  Members added: $added  Skipped: $skipped  Memberships in CSV: $($memberships.Count)"
