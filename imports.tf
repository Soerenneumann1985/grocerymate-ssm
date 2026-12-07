# Von Hand in der AWS-Konsole angelegt bzw. neu angelegt (26.11.2026).
# import = Terraform uebernimmt Vorhandenes, statt es neu anzulegen.
# Nach dem erfolgreichen Apply darf diese Datei geloescht werden.

import {
  to = aws_lb.app
  id = "arn:aws:elasticloadbalancing:eu-central-1:221337514631:loadbalancer/app/grocerymate-ALB/68bbad21236ded8f"
}

import {
  to = aws_lb_listener.http
  id = "arn:aws:elasticloadbalancing:eu-central-1:221337514631:listener/app/grocerymate-ALB/68bbad21236ded8f/3ebef5f6de6b27a1"
}

import {
  to = aws_vpc_security_group_ingress_rule.ec2_from_alb
  id = "sgr-02d2a6c544d36b770"
}
