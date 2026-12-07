output "function_name" {
  description = "Name of the parker Lambda. Invoke it by hand to park or unpark early."
  value       = aws_lambda_function.parker.function_name
}

output "schedule_names" {
  description = "EventBridge Scheduler schedules created, keyed <service>-park / <service>-unpark."
  value       = sort(keys(aws_scheduler_schedule.this))
}
