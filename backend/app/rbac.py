"""Role-based access control. One matrix, used by every router. Deny by default."""

CASE_READ = "cases.read"
CASE_READ_ASSIGNED = "cases.read_assigned"
CASE_REVIEW = "cases.review"
CASE_ASSIGN = "cases.assign"
CASE_VERIFY = "cases.verify"
CASE_RESOLVE = "cases.resolve"
CASE_ENFORCE = "cases.enforce"
ANALYTICS = "analytics.read"
USERS = "users.manage"
MESSAGES_SEND = "messages.send"
ADS = "ads.manage"
REWARDS = "rewards.manage"
AUDIT_READ = "audit.read"
AUDIT_PURGE = "audit.purge"
SETTINGS = "settings.manage"
DEPLOY = "deployment.manage"
WALLET = "wallet.use"

_FIELD = {CASE_READ_ASSIGNED, CASE_VERIFY}
_REVIEW = {CASE_READ, CASE_REVIEW, ANALYTICS}
_SUPERVISOR = _REVIEW | _FIELD | {CASE_ASSIGN, CASE_RESOLVE, CASE_ENFORCE}
_ADMIN = _SUPERVISOR | {USERS, MESSAGES_SEND, ADS, REWARDS, AUDIT_READ, AUDIT_PURGE, SETTINGS, DEPLOY}

ROLE_PERMISSIONS: dict[str, frozenset[str]] = {
    "reporter": frozenset({WALLET}),
    "field_officer": frozenset(_FIELD),
    "review_officer": frozenset(_REVIEW),
    "supervisor": frozenset(_SUPERVISOR),
    "admin": frozenset(_ADMIN),
}

ROLE_LABELS = {
    "reporter": "Community reporter",
    "field_officer": "Field officer",
    "review_officer": "Review officer",
    "supervisor": "Supervisor",
    "admin": "Administrator",
}

STAFF_ROLES = frozenset(ROLE_PERMISSIONS) - {"reporter"}


def permissions_for(role: str) -> frozenset[str]:
    return ROLE_PERMISSIONS.get(role, frozenset())


def can(role: str, permission: str) -> bool:
    return permission in permissions_for(role)
