# One monthly AWS Budget per team, filtered on the `team` cost allocation tag.
# Alerts at 80% forecasted and 100% actual. The tag must be activated as a
# cost allocation tag in Billing (see modules/platform activate_cost_allocation_tags).

resource "aws_budgets_budget" "team" {
  for_each = var.budgets

  name         = "${var.platform_name}-${var.environment}-${each.key}"
  budget_type  = "COST"
  limit_amount = format("%.2f", each.value.limit_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  cost_filter {
    name   = "TagKeyValue"
    values = [format("user:team$%s", each.key)]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = each.value.notify
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = each.value.notify
  }
}
