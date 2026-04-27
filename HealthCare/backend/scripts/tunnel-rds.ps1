# =====================================================================
# Open an SSM port-forward tunnel from this laptop to RDS Postgres.
# =====================================================================
# What it does:
#   1. Refreshes the AWS SSO session (no-op if still valid).
#   2. Opens an SSM Session Manager port-forwarding session that maps
#      localhost:5432 → careplan-db:5432 via a tiny EC2 bastion inside
#      the VPC.
#   3. Leaves the tunnel running in the foreground until you Ctrl-C it.
#
# While the tunnel is up, the backend's `.env` should treat the DB host
# as `localhost` (or `127.0.0.1`) on port 5432. The SSM tunnel forwards
# packets to the real RDS endpoint inside AWS — your laptop never needs
# to be allow-listed in the RDS security group.
#
# Usage (from PowerShell):
#     scripts\tunnel-rds.ps1
#
# Then in a SECOND PowerShell window:
#     $env:PGSSLMODE = "require"
#     uvicorn main:app --host 0.0.0.0 --port 8002 --reload
#
# Edit BASTION_INSTANCE_ID below once your AWS partner sends it.
# =====================================================================

param(
    [string]$Profile = "CarePlanAdmin",
    [string]$BastionInstanceId = "i-REPLACE_WITH_INSTANCE_ID",
    [string]$RemoteHost = "careplan-db.cw3emk4aiecz.us-east-1.rds.amazonaws.com",
    [int]$RemotePort = 5432,
    [int]$LocalPort = 5432
)

if ($BastionInstanceId -eq "i-REPLACE_WITH_INSTANCE_ID") {
    Write-Host "ERROR: Set BASTION_INSTANCE_ID first (line 28 of this file)." -ForegroundColor Red
    Write-Host "       Ask your AWS partner to launch a t3.micro EC2 in the careplan-db VPC"
    Write-Host "       with the AmazonSSMManagedInstanceCore policy on its instance role."
    exit 1
}

$env:AWS_PROFILE = $Profile

# Refresh SSO if needed (idempotent — does nothing if session is fresh)
$identity = aws sts get-caller-identity --profile $Profile 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "SSO session expired — opening browser to refresh..." -ForegroundColor Yellow
    aws sso login --profile $Profile
}

Write-Host ""
Write-Host "=== SSM tunnel ==="                               -ForegroundColor Cyan
Write-Host "   Profile:   $Profile"
Write-Host "   Bastion:   $BastionInstanceId"
Write-Host "   Remote:    ${RemoteHost}:${RemotePort}"
Write-Host "   Local:     127.0.0.1:${LocalPort}"
Write-Host ""
Write-Host "Tunnel will stay open in this window. Ctrl-C to close."
Write-Host "=================="
Write-Host ""

aws ssm start-session `
    --profile $Profile `
    --target $BastionInstanceId `
    --document-name AWS-StartPortForwardingSessionToRemoteHost `
    --parameters "{`"host`":[`"$RemoteHost`"],`"portNumber`":[`"$RemotePort`"],`"localPortNumber`":[`"$LocalPort`"]}"
