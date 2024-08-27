provider "aws" {
  region = "ap-southeast-1"  # Update to your region
}

# Fetch existing VPC
data "aws_vpc" "existing_vpc" {
  filter {
    name   = "tag:Name"
    values = ["main-vpc"]
  }
}

# Create VPC if it doesn't exist
resource "aws_vpc" "main" {
  count      = data.aws_vpc.existing_vpc.id == "" ? 1 : 0
  cidr_block = "10.0.0.0/16"
  tags = {
    Name = "main-vpc"
  }
}

# Fetch existing Subnets
data "aws_subnet" "existing_subnet_1" {
  filter {
    name   = "tag:Name"
    values = ["main-subnet-1"]
  }
}

data "aws_subnet" "existing_subnet_2" {
  filter {
    name   = "tag:Name"
    values = ["main-subnet-2"]
  }
}

# Create Subnets if they don't exist
resource "aws_subnet" "subnet_1" {
  count             = data.aws_subnet.existing_subnet_1.id == "" ? 1 : 0
  vpc_id            = aws_vpc.main[count.index].id
  cidr_block        = "10.0.1.0/24"
  availability_zone = "ap-southeast-1a"
  tags = {
    Name = "main-subnet-1"
  }
}

resource "aws_subnet" "subnet_2" {
  count             = data.aws_subnet.existing_subnet_2.id == "" ? 1 : 0
  vpc_id            = aws_vpc.main[count.index].id
  cidr_block        = "10.0.2.0/24"
  availability_zone = "ap-southeast-1b"
  tags = {
    Name = "main-subnet-2"
  }
}

# Fetch existing Internet Gateway
data "aws_internet_gateway" "existing_igw" {
  filter {
    name   = "tag:Name"
    values = ["main-igw"]
  }
}

# Create Internet Gateway if it doesn't exist
resource "aws_internet_gateway" "main" {
  count = data.aws_internet_gateway.existing_igw.id == "" ? 1 : 0
  vpc_id = aws_vpc.main[count.index].id
  tags = {
    Name = "main-igw"
  }
}

# Fetch existing Route Table
data "aws_route_table" "existing_route_table" {
  filter {
    name   = "tag:Name"
    values = ["main-route-table"]
  }
}

# Create Route Table if it doesn't exist
resource "aws_route_table" "main" {
  count = data.aws_route_table.existing_route_table.id == "" ? 1 : 0
  vpc_id = aws_vpc.main[count.index].id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "main-route-table"
  }
}

# Associate Subnets with Route Table
resource "aws_route_table_association" "subnet_1_association" {
  count          = data.aws_route_table.existing_route_table.id == "" ? 1 : 0
  subnet_id      = aws_subnet.subnet_1.id
  route_table_id = aws_route_table.main.id
}

resource "aws_route_table_association" "subnet_2_association" {
  count          = data.aws_route_table.existing_route_table.id == "" ? 1 : 0
  subnet_id      = aws_subnet.subnet_2.id
  route_table_id = aws_route_table.main.id
}

# Fetch existing Security Groups
data "aws_security_group" "existing_instance_sg" {
  filter {
    name   = "tag:Name"
    values = ["instance-sg"]
  }
}

data "aws_security_group" "existing_lb_sg" {
  filter {
    name   = "tag:Name"
    values = ["lb-sg"]
  }
}

# Create Security Group for EC2 Instances if it doesn't exist
resource "aws_security_group" "instance_sg" {
  count        = data.aws_security_group.existing_instance_sg.id == "" ? 1 : 0
  name_prefix  = "instance-sg"
  description  = "Security group for EC2 instances"
  vpc_id       = aws_vpc.main[count.index].id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 8000
    to_port     = 8000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "instance-sg"
  }
}

# Create Security Group for Load Balancer if it doesn't exist
resource "aws_security_group" "lb_sg" {
  count        = data.aws_security_group.existing_lb_sg.id == "" ? 1 : 0
  name_prefix  = "lb-sg"
  description  = "Security group for load balancer"
  vpc_id       = aws_vpc.main[count.index].id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "lb-sg"
  }
}

# Fetch existing Key Pair
data "aws_key_pair" "existing_key_pair" {
  key_name = "deployer-key"
}

# Create Key Pair if it doesn't exist
resource "aws_key_pair" "deployer_key" {
  count      = data.aws_key_pair.existing_key_pair.id == "" ? 1 : 0
  key_name   = "deployer-key"
  public_key = file("~/.ssh/id_rsa.pub")
}

# Create EC2 Instances
resource "aws_instance" "app_instances" {
  count         = 2
  ami           = "ami-0d0cdd678c2a3e7cc"  # Ubuntu 22.04 LTS AMI for ap-southeast-1
  instance_type = "t2.medium"
  key_name      = aws_key_pair.deployer_key.key_name
  subnet_id     = element([aws_subnet.subnet_1.id, aws_subnet.subnet_2.id], count.index)
  security_groups = [aws_security_group.instance_sg.name]

  tags = {
    Name = "app-instance-${count.index + 1}"
  }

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

# Fetch existing Load Balancer
data "aws_lb" "existing_lb" {
  name = "app-lb"
}

# Create Load Balancer if it doesn't exist
resource "aws_lb" "app_lb" {
  count               = data.aws_lb.existing_lb.id == "" ? 1 : 0
  name                = "app-lb"
  internal            = false
  load_balancer_type  = "application"
  security_groups     = [aws_security_group.lb_sg.id]
  subnets             = [aws_subnet.subnet_1.id, aws_subnet.subnet_2.id]

  enable_deletion_protection = false
}

# Create Target Group
resource "aws_lb_target_group" "app_tg" {
  name        = "app-tg"
  port        = 8000
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main[count.index].id
  target_type = "instance"

  health_check {
    path                = "/health"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 5
    unhealthy_threshold = 2
    matcher             = "200"
  }
}

# Register Instances with Target Group
resource "aws_lb_target_group_attachment" "app_tg_attachment" {
  count            = 2
  target_group_arn = aws_lb_target_group.app_tg.arn
  target_id        = aws_instance.app_instances[count.index].id
  port             = 8000
}

# Create Listener for Load Balancer
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app_lb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app_tg.arn
  }
}

output "lb_dns_name" {
  value = aws_lb.app_lb.dns_name
}
