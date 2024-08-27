
# Data sources
data "aws_vpcs" "all_vpcs" {}

data "aws_subnets" "all_subnets" {
  vpc_id = aws_vpc.main.id
}

data "aws_internet_gateways" "all_internet_gateways" {}

data "aws_route_tables" "all_route_tables" {
  filters {
    name   = "vpc-id"
    values = [aws_vpc.main.id]
  }
}

data "aws_security_groups" "all_security_groups" {
  filters {
    name   = "vpc-id"
    values = [aws_vpc.main.id]
  }
}

data "aws_key_pairs" "all_key_pairs" {}

data "aws_instances" "all_instances" {
  filters {
    name   = "instance-state-name"
    values = ["running", "pending"]
  }
}

data "aws_lb_target_groups" "all_target_groups" {
  filters {
    name   = "vpc-id"
    values = [aws_vpc.main.id]
  }
}

data "aws_lb_target_group_attachments" "all_attachments" {
  target_group_arn = aws_lb_target_group.main.arn
}

data "aws_lb_listeners" "all_listeners" {
  load_balancer_arn = aws_lb.main.arn
}

# VPC
resource "aws_vpc" "main" {
  count = length(data.aws_vpcs.all_vpcs.ids) > 0 ? 0 : 1
  cidr_block = "10.0.0.0/16"
}

# Subnets
resource "aws_subnet" "subnet_a" {
  count = length(data.aws_subnets.all_subnets.ids) > 1 ? 0 : 1
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.1.0/24"
  availability_zone = "ap-southeast-1a"
}

resource "aws_subnet" "subnet_b" {
  count = length(data.aws_subnets.all_subnets.ids) > 1 ? 0 : 1
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.2.0/24"
  availability_zone = "ap-southeast-1b"
}

# Internet Gateway
resource "aws_internet_gateway" "main" {
  count = length(data.aws_internet_gateways.all_internet_gateways.ids) > 0 ? 0 : 1
  vpc_id = aws_vpc.main.id
}

# Route Table
resource "aws_route_table" "main" {
  count = length(data.aws_route_tables.all_route_tables.ids) > 0 ? 0 : 1
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
}

resource "aws_route_table_association" "subnet_a" {
  count = length([for assoc in data.aws_route_tables.all_route_tables.ids : assoc]) > 0 ? 0 : 1
  subnet_id      = aws_subnet.subnet_a.id
  route_table_id = aws_route_table.main.id
}

resource "aws_route_table_association" "subnet_b" {
  count = length([for assoc in data.aws_route_tables.all_route_tables.ids : assoc]) > 0 ? 0 : 1
  subnet_id      = aws_subnet.subnet_b.id
  route_table_id = aws_route_table.main.id
}

# Security Groups
resource "aws_security_group" "ec2_sg" {
  count = length(data.aws_security_groups.all_security_groups.ids) > 0 ? 0 : 1
  vpc_id = aws_vpc.main.id
}

resource "aws_security_group" "lb_sg" {
  count = length(data.aws_security_groups.all_security_groups.ids) > 0 ? 0 : 1
  vpc_id = aws_vpc.main.id
}

# Key Pair
resource "aws_key_pair" "main" {
  count = length(data.aws_key_pairs.all_key_pairs.keys) > 0 ? 0 : 1
  key_name   = "deployer_key"
  public_key = file("~/.ssh/id_rsa.pub")
}

# EC2 Instances
resource "aws_instance" "instance_a" {
  count = length([for instance in data.aws_instances.all_instances.ids : instance]) > 1 ? 0 : 1
  ami           = "ami-0d0cdd678c2a3e7cc"
  instance_type = "t2.medium"
  subnet_id     = aws_subnet.subnet_a.id
  key_name       = aws_key_pair.main.key_name
  security_groups = [aws_security_group.ec2_sg.id]
  user_data = <<-EOF
                #!/bin/bash
                apt-get update -y

                #Install docker
                sudo apt install docker.io -y
                sudo usermod -aG docker ubuntu
                newgrp docker
                sudo chmod 777 /var/run/docker.sock
                docker version
                sudo curl -L "https://github.com/docker/compose/releases/download/1.29.2/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
                sudo chmod +x /usr/local/bin/docker-compose
                docker-compose --version

                # Run docker
                systemctl start docker
                systemctl enable docker
                
                # Run sonar
                docker run -d --name sonar -p 9000:9000 sonarqube:lts-community

                # Install Trivy
                sudo apt-get install wget apt-transport-https gnupg lsb-release -y
                wget -qO - https://aquasecurity.github.io/trivy-repo/deb/public.key | gpg --dearmor | sudo tee /usr/share/keyrings/trivy.gpg > /dev/null
                echo "deb [signed-by=/usr/share/keyrings/trivy.gpg] https://aquasecurity.github.io/trivy-repo/deb $(lsb_release -sc) main" | sudo tee -a /etc/apt/sources.list.d/trivy.list
                sudo apt-get update
                sudo apt-get install trivy -y

                # Install Terraform
                sudo apt install wget -y
                wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
                echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
                sudo apt update && sudo apt install terraform

                # Install kubectl
                # sudo apt update
                # sudo apt install curl -y
                # curl -LO https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl
                # sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
                # kubectl version --client

                # Install AWS CLI 
                # curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
                # sudo apt-get install unzip -y
                # unzip awscliv2.zip
                # sudo ./aws/install

                # Install nodejs
                sudo apt install nodejs -y
                sudo apt install npm -y
                node -v
                npm -v
                sudo apt update
                curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.35.3/install.sh | bash
                export NVM_DIR="$HOME/.nvm"
                [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
                [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
                nvm --version
                nvm install node                
              EOF
}

resource "aws_instance" "instance_b" {
  count = length([for instance in data.aws_instances.all_instances.ids : instance]) > 1 ? 0 : 1
  ami           = "ami-0d0cdd678c2a3e7cc"
  instance_type = "t2.medium"
  subnet_id     = aws_subnet.subnet_b.id
  key_name       = aws_key_pair.main.key_name
  security_groups = [aws_security_group.ec2_sg.id]
  user_data = <<-EOF
                #!/bin/bash
                apt-get update -y

                #Install docker
                sudo apt install docker.io -y
                sudo usermod -aG docker ubuntu
                newgrp docker
                sudo chmod 777 /var/run/docker.sock
                docker version
                sudo curl -L "https://github.com/docker/compose/releases/download/1.29.2/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
                sudo chmod +x /usr/local/bin/docker-compose
                docker-compose --version

                # Run docker
                systemctl start docker
                systemctl enable docker
                
                # Run sonar
                docker run -d --name sonar -p 9000:9000 sonarqube:lts-community

                # Install Trivy
                sudo apt-get install wget apt-transport-https gnupg lsb-release -y
                wget -qO - https://aquasecurity.github.io/trivy-repo/deb/public.key | gpg --dearmor | sudo tee /usr/share/keyrings/trivy.gpg > /dev/null
                echo "deb [signed-by=/usr/share/keyrings/trivy.gpg] https://aquasecurity.github.io/trivy-repo/deb $(lsb_release -sc) main" | sudo tee -a /etc/apt/sources.list.d/trivy.list
                sudo apt-get update
                sudo apt-get install trivy -y

                # Install Terraform
                sudo apt install wget -y
                wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
                echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
                sudo apt update && sudo apt install terraform

                # Install kubectl
                # sudo apt update
                # sudo apt install curl -y
                # curl -LO https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl
                # sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
                # kubectl version --client

                # Install AWS CLI 
                # curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
                # sudo apt-get install unzip -y
                # unzip awscliv2.zip
                # sudo ./aws/install

                # Install nodejs
                sudo apt install nodejs -y
                sudo apt install npm -y
                node -v
                npm -v
                sudo apt update
                curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.35.3/install.sh | bash
                export NVM_DIR="$HOME/.nvm"
                [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
                [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
                nvm --version
                nvm install node                
              EOF
}

# Load Balancer
resource "aws_lb" "main" {
  count = length(data.aws_lb_target_groups.all_target_groups.ids) > 0 ? 0 : 1
  name               = "main-lb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.lb_sg.id]
  subnets            = [aws_subnet.subnet_a.id, aws_subnet.subnet_b.id]
}

# Target Group
resource "aws_lb_target_group" "main" {
  count = length(data.aws_lb_target_groups.all_target_groups.ids) > 0 ? 0 : 1
  name     = "main-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id
}

# Listener
resource "aws_lb_listener" "http" {
  count = length(data.aws_lb_listeners.all_listeners.ids) > 0 ? 0 : 1
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "forward"
    target_group_arn = aws_lb_target_group.main.arn
  }
}

# Target Group Registration
resource "aws_lb_target_group_attachment" "instance_a" {
  count = length([for attachment in data.aws_lb_target_group_attachments.all_attachments.ids : attachment]) > 0 ? 0 : 1
  target_group_arn = aws_lb_target_group.main.arn
  target_id        = aws_instance.instance_a.id
  port             = 80
}

resource "aws_lb_target_group_attachment" "instance_b" {
  count = length([for attachment in data.aws_lb_target_group_attachments.all_attachments.ids : attachment]) > 0 ? 0 : 1
  target_group_arn = aws_lb_target_group.main.arn
  target_id        = aws_instance.instance_b.id
  port             = 80
}

# Output Load Balancer DNS
output "load_balancer_dns_name" {
  value = aws_lb.main.dns_name
}