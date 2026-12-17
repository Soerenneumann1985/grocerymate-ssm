# Von Hand in der AWS-Konsole angelegt bzw. neu angelegt (26.11.2026).
# import = Terraform uebernimmt Vorhandenes, statt es neu anzulegen.
# Nach dem erfolgreichen Apply darf diese Datei geloescht werden.

import {
  to = aws_vpc_security_group_ingress_rule.ec2_from_alb
  id = "sgr-02d2a6c544d36b770"
}
