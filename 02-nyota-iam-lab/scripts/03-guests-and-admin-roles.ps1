<#
Lab 0, script 3: finish the planted findings.

Part A: invite the four external guests from data/roster.csv, set their
        details, and add Ruth Chelimo to SG-SP-Finance-Members.
Part B: assign the Global Administrator role to the five planted accounts.

Dry run by default. Nothing changes until you add -Apply.
Safe to run again: existing guests, memberships and role assignments are skipped.

Usage:
  ./03-guests-and-admin-roles.ps1            # dry run
  ./03-guests-and-admin-roles.ps1 -Apply
#>
param(
    [string]$RosterPath = "$PSScriptRoot/../data/roster.csv",
    [switch]$Apply
)

$ExpectedTenantId = "49de3933-afc6-4f9f-886a-4a6692e1e17f"
$ExpectedName     = "Nyota Freight"

Connect-MgGraph -TenantId $ExpectedTenantId -Scopes `
    "User.Invite.All", "User.ReadWrite.All", "Group.ReadWrite.All", "GroupMember.ReadWrite.All", `
    "RoleManagement.ReadWrite.Directory", "Organization.Read.All", "Domain.Read.All" -NoWelcome

# Safety check: stop unless this is the lab tenant.
$org = Get-MgOrganization
if ($org.Id -ne $ExpectedTenantId -or $org.DisplayName -ne $ExpectedName) {
    throw "Connected to '$($org.DisplayName)' ($($org.Id)). Expected '$ExpectedName'. Stopping."
}
$domain = (Get-MgDomain | Where-Object { $_.IsDefault }).Id
Write-Host "Tenant: $($org.DisplayName)  Domain: $domain  Mode: $(if ($Apply) { 'APPLY' } else { 'DRY RUN' })"

# ---------- Part A: guests ----------
$companies = @{
    'crestline-assurance.example' = 'Crestline Assurance'
    'mcf-agents.example'          = 'Mombasa Clearing and Forwarding'
}
$guests   = Import-Csv $RosterPath | Where-Object { $_.AccountType -eq 'Guest' }
$guestIds = @{}

foreach ($g in $guests) {
    $found = Get-MgUser -Filter "mail eq '$($g.ExternalEmail)'" -ErrorAction SilentlyContinue
    if ($found) {
        Write-Host "guest exists   $($g.ExternalEmail)"
        $guestIds[$g.Alias] = $found.Id
        continue
    }
    if (-not $Apply) {
        Write-Host "would invite   $($g.ExternalEmail)  ($($g.JobTitle))"
        continue
    }
    try {
        $inv = New-MgInvitation -InvitedUserEmailAddress $g.ExternalEmail `
            -InvitedUserDisplayName $g.DisplayName `
            -InviteRedirectUrl "https://myapplications.microsoft.com" `
            -SendInvitationMessage:$false
        $guestIds[$g.Alias] = $inv.InvitedUser.Id
        $company = $companies[$g.ExternalEmail.Split('@')[1]]
        Update-MgUser -UserId $inv.InvitedUser.Id -Department $g.Department `
            -JobTitle $g.JobTitle -CompanyName $company
        Write-Host "guest invited  $($g.ExternalEmail)"
    }
    catch {
        Write-Warning "Could not invite $($g.ExternalEmail): $($_.Exception.Message)"
    }
}

# Ruth Chelimo stays in the Finance SharePoint group (planted finding).
$financeGroup = Get-MgGroup -Filter "displayName eq 'SG-SP-Finance-Members'"
if (-not $financeGroup) { throw "SG-SP-Finance-Members not found. Run script 2 first." }
if (-not $Apply) {
    Write-Host "would add      ruth.chelimo to SG-SP-Finance-Members"
}
elseif ($guestIds.ContainsKey('ruth.chelimo')) {
    $members = @(Get-MgGroupMember -GroupId $financeGroup.Id -All | ForEach-Object { $_.Id })
    if ($members -notcontains $guestIds['ruth.chelimo']) {
        New-MgGroupMemberByRef -GroupId $financeGroup.Id -BodyParameter @{
            '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$($guestIds['ruth.chelimo'])"
        }
        Write-Host "member added   ruth.chelimo -> SG-SP-Finance-Members"
    }
}

# ---------- Part B: planted Global Administrators ----------
$globalAdminTemplate = '62e90394-69f5-4237-9190-012177145e10'
$role = Get-MgDirectoryRole -Filter "roleTemplateId eq '$globalAdminTemplate'"
if (-not $role) { throw "Global Administrator role is not active in this tenant." }
$current = @(Get-MgDirectoryRoleMember -DirectoryRoleId $role.Id -All | ForEach-Object { $_.Id })

$targets = @('adm-brian.kiprop', 'adm-kelvin.ouko', 'adm-irene.wangari', 'esther.chebet', 'victor.odhiambo')
$assigned = 0
foreach ($alias in $targets) {
    $user = Get-MgUser -Filter "userPrincipalName eq '$alias@$domain'"
    if (-not $user) { Write-Warning "User not found: $alias"; continue }
    if ($current -contains $user.Id) { Write-Host "role exists    $alias"; continue }
    if (-not $Apply) { Write-Host "would assign   Global Administrator -> $alias"; continue }
    New-MgDirectoryRoleMemberByRef -DirectoryRoleId $role.Id -BodyParameter @{
        '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$($user.Id)"
    }
    Write-Host "role assigned  Global Administrator -> $alias"
    $assigned++
}

Write-Host "Done. Guests in roster: $($guests.Count)  Guests known: $($guestIds.Count)  Roles assigned: $assigned"
