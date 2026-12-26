#!/bin/bash
# Source this: sets the Dev account variables and prints the CDK context for the study stack.
export AWS_PROFILE=syd AWS_REGION=ap-southeast-6 AWS_DEFAULT_REGION=ap-southeast-6
export CDK_DEFAULT_REGION=ap-southeast-6 CDK_DEFAULT_ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
exp() { aws cloudformation list-exports --query "Exports[?Name=='TAK-Demo-BaseInfra-$1'].Value" --output text; }
VPC_ID="$(exp VpcId)"
SUBNET_A="$(exp SubnetPrivateA)"; SUBNET_B="$(exp SubnetPrivateB)"
az() { aws ec2 describe-subnets --subnet-ids "$1" --query 'Subnets[0].AvailabilityZone' --output text; }
AZS="$(az "${SUBNET_A}"),$(az "${SUBNET_B}")"
export CDK_CONTEXT="--context vpcId=${VPC_ID} --context subnetIds=${SUBNET_A},${SUBNET_B} --context azs=${AZS}"
echo "account ${CDK_DEFAULT_ACCOUNT} ${CDK_CONTEXT}"
