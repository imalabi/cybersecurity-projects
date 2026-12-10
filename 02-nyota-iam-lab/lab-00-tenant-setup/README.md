# Lab 0: Tenant build

Builds the Nyota Freight Ltd identity environment in a free Microsoft Entra ID tenant. Every later lab in this repo runs against it.

## Goal

Create a realistic tenant that is small enough to manage and messy enough to review: 69 identities, 25 groups, guests, admin accounts, service accounts and a set of planted access problems for Lab 1 to find.

## Environment

| Item | Value |
|---|---|
| Tenant | Nyota Freight |
| Domain | nyotafreightoutlook.onmicrosoft.com |
| Licence | Microsoft Entra ID Free |
| Tooling | PowerShell 7.7.1, Microsoft Graph PowerShell SDK |
| Cost | 0 |

## What was built

| Object | Count |
|---|---|
| Employees | 50 |
| Contractors | 4 |
| Admin accounts (adm-*) | 5 |
| Break-glass accounts | 2 |
| Service accounts (svc-*) | 3 |
| Guests | 4 |
| Security groups | 25 |
| Group memberships | 189 |
| Global Administrator assignments | 6 |

All data comes from `data/roster.csv`, `data/groups.csv` and `data/memberships.csv`. The scripts read the CSVs, so changing the company means editing data, not code.

## Scripts

Run from the `scripts` folder in PowerShell 7. Each new window needs:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

| Script | Does |
|---|---|
| `01-create-users.ps1` | Creates the 64 non-guest accounts, then sets managers |
| `02-create-groups.ps1` | Creates groups, owners and memberships |
| `03-guests-and-admin-roles.ps1` | Invites 4 guests, assigns Global Administrator |
| `04-assign-p2-licenses.ps1` | Assigns P2 licences (only after a P2 trial is active) |

Design rules used in every script:

- **Dry run by default.** Nothing changes without `-Apply`.
- **Idempotent.** Running twice skips what already exists.
- **Tenant safety check.** Each script compares the connected tenant ID with the expected one and stops if they differ. This protects the real work tenant from a wrong sign-in.
- **Secrets stay out of Git.** Generated passwords go to `out/`, which is in `.gitignore`.

## Run order

```powershell
./01-create-users.ps1            # dry run
./01-create-users.ps1 -Apply
./02-create-groups.ps1
./02-create-groups.ps1 -Apply
./03-guests-and-admin-roles.ps1
./03-guests-and-admin-roles.ps1 -Apply
```

## Verification

Checked in the portal after the scripts ran (see `evidence/`):

- Overview shows 69 users and 25 groups, with Entra's own alert that 6 Global Administrators exceeds the recommended 5.
- Users list shows the guest Agnes Wanjala from Crestline Assurance.
- `SG-APP-BC-Approver` has 6 members, `SG-APP-Fleet-Admin` has 3 members and no owners.

## Licensing limits found

The free tier covers building and Conditional Access prerequisites only in part. These need a trial:

| Capability | Needs |
|---|---|
| Access reviews, PIM, entitlement management | Entra ID P2 or ID Governance |
| Lifecycle workflows | ID Governance (P2 is a prerequisite) |
| Conditional Access | P1 or P2 |

The tenant has no Azure subscription, and a second free Azure account was refused for the same person, so P2 is a 30-day trial taken when the governance labs are ready to run back to back. See `evidence/17` to `21`.

## Evidence index

| File | Shows |
|---|---|
| 00 | PowerShell 7 install |
| 01 | Tenant properties and security defaults |
| 02 | Overview before seeding |
| 03 | Tenant ID safety check |
| 04 to 05 | User creation, dry run and apply |
| 06 to 07 | Group creation, dry run and apply |
| 08 to 09 | Guests and admin roles, dry run and apply |
| 10 to 13 | Verification: overview, users, groups, Global Administrators |
| 14 to 16 | Planted findings: BC Approver members, Fleet Admin members, Fleet Admin with no owners |
| 17 to 21 | Licensing limits and the P2 trial offer |

## Lessons

- A free Azure account is limited to one per person. Plan the tenant and the sign-in account together before building.
- A tenant ID check in the script is cheaper than recovering from running against the wrong directory.
- Guest sign-in dates cannot be backdated, so the stale guest finding is a guest who never signed in.
- Security defaults must be turned off before Conditional Access work in Lab 4.
