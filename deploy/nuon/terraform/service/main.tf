# Baserow itself: the official all-in-one image (copied by Nuon into the install's ECR repository) as one Fargate task
# in the install's private subnets, behind the load balancer, using the RDS database, the Valkey cache and the S3
# bucket the other components made. Every secret reaches the task from Secrets Manager at start; Terraform never sees
# a value. The task reaches S3 with its own role, so no access key exists anywhere.
#
# Baserow makes the first account to sign up its instance admin. A short-lived second container in the same task
# signs that account up for the customer's admin email with the generated password the moment Baserow answers, then
# turns open sign-up off, so no stranger can claim the instance.

data "aws_partition" "current" {}
data "aws_caller_identity" "current" {}

locals {
  name      = "baserow-${var.install_id}"
  log_group = "/ecs/${local.name}"
  # Built from the name, known before apply, as every ARN the plan shows for a role.
  app_boundary_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/${local.name}-app-boundary"
  arn       = "arn:${data.aws_partition.current.partition}"
  account   = data.aws_caller_identity.current.account_id
  bucket_arn = "${local.arn}:s3:::${var.bucket_name}"
  secrets   = [var.db_password_arn, var.redis_auth_token_arn, var.secret_key_arn, var.jwt_signing_key_arn, var.admin_password_arn]

  # What the task may do at start: pull its image, write its logs, read its secrets. Every ARN in these policies is
  # built from names known before apply, so the plan the customer approves shows exactly what each role allows.
  start_statements = [
    {
      Sid      = "EcrLogin"
      Effect   = "Allow"
      Action   = ["ecr:GetAuthorizationToken"]
      Resource = "*"
    },
    {
      Sid      = "PullTheInstallImage"
      Effect   = "Allow"
      Action   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      Resource = "${local.arn}:ecr:${var.region}:${local.account}:repository/${var.install_id}"
    },
    {
      Sid      = "WriteItsLogs"
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${local.arn}:logs:${var.region}:${local.account}:log-group:${local.log_group}:*"
    },
    {
      Sid      = "ReadItsSecrets"
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = local.secrets
    },
    {
      Sid       = "DecryptThoseSecrets"
      Effect    = "Allow"
      Action    = ["kms:Decrypt"]
      Resource  = "*"
      Condition = { StringLike = { "kms:ViaService" = "secretsmanager.*.amazonaws.com" } }
    },
  ]

  # What Baserow itself may do while it runs: keep files in its own bucket, nothing else.
  run_statements = [
    {
      Sid      = "ListItsBucket"
      Effect   = "Allow"
      Action   = ["s3:ListBucket"]
      Resource = local.bucket_arn
    },
    {
      Sid      = "FilesInItsBucket"
      Effect   = "Allow"
      Action   = ["s3:DeleteObject", "s3:GetObject", "s3:GetObjectAcl", "s3:PutObject", "s3:PutObjectAcl"]
      Resource = "${local.bucket_arn}/*"
    },
  ]

  # Run once beside Baserow: wait until it answers, sign up the admin, sign in, and turn open sign-up off. Prints
  # only status codes and Baserow's error codes, never a password or token.
  create_admin = <<-PY
    import json, os, sys, time, urllib.request, urllib.error
    base = 'http://127.0.0.1:80'
    host = os.environ['APP_HOST']
    def call(method, path, body=None, token=None):
        headers = {'Host': host, 'Content-Type': 'application/json'}
        if token:
            headers['Authorization'] = 'JWT ' + token
        data = None if body is None else json.dumps(body).encode()
        req = urllib.request.Request(base + path, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                return r.status, json.loads(r.read() or b'{}')
        except urllib.error.HTTPError as e:
            try:
                return e.code, json.loads(e.read() or b'{}')
            except Exception:
                return e.code, {}
        except Exception:
            return 0, {}
    for _ in range(270):
        if call('GET', '/api/_health/')[0] == 200:
            break
        time.sleep(10)
    else:
        print('Baserow did not answer in 45 minutes'); sys.exit(1)
    email, password = os.environ['ADMIN_EMAIL'], os.environ['ADMIN_PASSWORD']
    status, body = call('POST', '/api/user/', {'name': 'Admin', 'email': email, 'password': password, 'authenticate': False})
    if status == 200:
        print('made the admin account')
    elif body.get('error') == 'ERROR_EMAIL_ALREADY_EXISTS':
        print('the admin account exists already')
    else:
        print('sign-up answered', status, body.get('error')); sys.exit(1)
    status, body = call('POST', '/api/user/token-auth/', {'email': email, 'password': password})
    if status != 200:
        print('sign-in answered', status, body.get('error')); sys.exit(1)
    status, body = call('PATCH', '/api/settings/update/', {'allow_new_signups': False}, body.get('access_token'))
    print('turned open sign-up off' if status == 200 else 'settings answered %s %s' % (status, body.get('error')))
    sys.exit(0 if status == 200 else 1)
  PY

  environment = [
    { name = "BASEROW_PUBLIC_URL", value = "https://${var.domain_name}" },
    # The load balancer passes only Baserow's own hostname; its health checks arrive with the task's IP.
    { name = "BASEROW_EXTRA_ALLOWED_HOSTS", value = "*" },
    { name = "DISABLE_VOLUME_CHECK", value = "yes" },
    { name = "DATABASE_HOST", value = var.db_address },
    { name = "DATABASE_PORT", value = var.db_port },
    { name = "DATABASE_NAME", value = "baserow" },
    { name = "DATABASE_USER", value = "baserow" },
    { name = "REDIS_HOST", value = var.cache_address },
    { name = "REDIS_PORT", value = "6379" },
    { name = "REDIS_PROTOCOL", value = "rediss" },
    { name = "AWS_STORAGE_BUCKET_NAME", value = var.bucket_name },
    { name = "AWS_S3_REGION_NAME", value = var.region },
    { name = "AWS_DEFAULT_ACL", value = "bucket-owner-full-control" },
    { name = "AWS_QUERYSTRING_AUTH", value = "true" },
    { name = "DOWNLOAD_FILE_VIA_XHR", value = "1" },
    { name = "BASEROW_AMOUNT_OF_WORKERS", value = "1" },
  ]
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [var.vpc_id]
  }

  tags = {
    "install.nuon.co/id"     = var.install_id
    "network.nuon.co/domain" = "internal"
  }
}

resource "aws_ecs_cluster" "app" {
  name = local.name

  setting {
    name  = "containerInsights"
    value = "disabled"
  }
}

resource "aws_cloudwatch_log_group" "app" {
  name              = local.log_group
  retention_in_days = 30
}

# The ceiling for every role this app makes: the install's AWS roles may create a role only with this boundary.
resource "aws_iam_policy" "app_boundary" {
  name        = "${local.name}-app-boundary"
  description = "The most any role the Baserow install makes may do."
  policy      = jsonencode({ Version = "2012-10-17", Statement = concat(local.start_statements, local.run_statements) })
}

locals {
  ecs_tasks_trust = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = local.account } }
    }]
  })
}

resource "aws_iam_role" "task_execution" {
  depends_on = [aws_iam_policy.app_boundary]

  name                 = "${local.name}-task-exec"
  description          = "Starts the Baserow task: pulls its image, writes its logs and reads its secrets."
  permissions_boundary = local.app_boundary_arn
  assume_role_policy   = local.ecs_tasks_trust
}

resource "aws_iam_role_policy" "task_execution" {
  name   = "start-baserow"
  role   = aws_iam_role.task_execution.name
  policy = jsonencode({ Version = "2012-10-17", Statement = local.start_statements })
}

resource "aws_iam_role" "task" {
  depends_on = [aws_iam_policy.app_boundary]

  name                 = "${local.name}-task"
  description          = "Baserow while it runs: keeps files in its own bucket."
  permissions_boundary = local.app_boundary_arn
  assume_role_policy   = local.ecs_tasks_trust
}

resource "aws_iam_role_policy" "task" {
  name   = "run-baserow"
  role   = aws_iam_role.task.name
  policy = jsonencode({ Version = "2012-10-17", Statement = local.run_statements })
}

resource "aws_security_group" "service" {
  name        = "${local.name}-service"
  description = "Baserow: the tasks, open only to the load balancer"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Baserow port 80, from the load balancer"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  egress {
    description = "The image registry, S3 and Secrets Manager (through the NAT gateway), the database and the cache"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_ecs_task_definition" "app" {
  family                   = local.name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = aws_iam_role.task_execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name         = "baserow"
      image        = "${var.image_repository}:${var.image_tag}"
      essential    = true
      portMappings = [{ containerPort = 80, protocol = "tcp" }]
      environment  = local.environment
      secrets = [
        { name = "DATABASE_PASSWORD", valueFrom = var.db_password_arn },
        { name = "REDIS_PASSWORD", valueFrom = var.redis_auth_token_arn },
        { name = "SECRET_KEY", valueFrom = var.secret_key_arn },
        { name = "BASEROW_JWT_SIGNING_KEY", valueFrom = var.jwt_signing_key_arn },
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.app.name
          awslogs-region        = var.region
          awslogs-stream-prefix = "baserow"
        }
      }
    },
    {
      name       = "create-admin"
      image      = "${var.image_repository}:${var.image_tag}"
      essential  = false
      entryPoint = ["python3", "-c"]
      command    = [local.create_admin]
      environment = [
        { name = "APP_HOST", value = var.domain_name },
        { name = "ADMIN_EMAIL", value = var.admin_email },
      ]
      secrets = [
        { name = "ADMIN_PASSWORD", valueFrom = var.admin_password_arn },
      ]
      dependsOn = [{ containerName = "baserow", condition = "START" }]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.app.name
          awslogs-region        = var.region
          awslogs-stream-prefix = "create-admin"
        }
      }
    },
  ])
}

resource "aws_ecs_service" "app" {
  name             = "baserow"
  cluster          = aws_ecs_cluster.app.id
  task_definition  = aws_ecs_task_definition.app.arn
  desired_count    = 1
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = data.aws_subnets.private.ids
    security_groups  = [aws_security_group.service.id, var.db_clients_security_group_id, var.cache_clients_security_group_id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = var.target_group_arn
    container_name   = "baserow"
    container_port   = 80
  }

  # Baserow's guide: the first start runs every migration, so give it 15 minutes before health checks count.
  health_check_grace_period_seconds = 900

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  enable_ecs_managed_tags = true
  propagate_tags          = "SERVICE"
  wait_for_steady_state   = true

  timeouts {
    create = "40m"
    update = "40m"
  }

  depends_on = [aws_iam_role_policy.task_execution, aws_iam_role_policy.task]
}
