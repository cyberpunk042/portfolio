# Non-secret settings of this root. Replace the example values (README §6.5):
#   aws sso-admin list-instances
#   aws identitystore list-groups --identity-store-id <id> --filters AttributePath=DisplayName,AttributeValue=<group>
#
# Each value to replace carries an EXAMPLE comment. Replace the value, then
# delete that comment: the apply job refuses to run while one is left.
identity_center = {
  instance_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef" # EXAMPLE
  region       = "ca-central-1"                                   # EXAMPLE
}

argocd_rbac = [
  # platform-team: manages Argo CD itself.
  { role = "ADMIN", identities = [{ id = "11111111-2222-3333-4444-555555555555", type = "SSO_GROUP" }] }, # EXAMPLE
  # engineering: sees projects; application access comes from project roles.
  { role = "VIEWER", identities = [{ id = "66666666-7777-8888-9999-000000000000", type = "SSO_GROUP" }] }, # EXAMPLE
]

# The platform team's incident permission set, provisioned by Identity Center.
break_glass_role_arns = [
  "arn:aws:iam::555566667777:role/aws-reserved/sso.amazonaws.com/ca-central-1/AWSReservedSSO_PlatformIncident_0123456789abcdef", # EXAMPLE
]
