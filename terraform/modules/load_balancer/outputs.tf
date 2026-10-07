output "load_balancer_ids" {
  description = "Explicitly requested verified Octavia service identifiers."
  value       = { for key, lb in openstack_lb_loadbalancer_v2.workload : key => lb.id }
}
output "listener_configuration" {
  description = "Reviewable HTTPS listener protocols and approved client allowlists."
  value       = { for key, listener in openstack_lb_listener_v2.https : key => { protocol = listener.protocol, allowed_cidrs = listener.allowed_cidrs } }
}
