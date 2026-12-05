import { Duration, RemovalPolicy, Stack, StackProps, CfnOutput } from 'aws-cdk-lib';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as ecs from 'aws-cdk-lib/aws-ecs';
import * as logs from 'aws-cdk-lib/aws-logs';
import * as sd from 'aws-cdk-lib/aws-servicediscovery';
import { Construct } from 'constructs';
import * as path from 'path';

/**
 * Throwaway stack: Ignite 2.18.0 server nodes on Fargate that find each other through a Cloud Map A record, and a client
 * task definition configured like TAK Server's cluster mode. Context (see scripts/00-env.sh): vpcId, subnetIds, azs.
 */
export class IgniteDiscoverySpike extends Stack {
  constructor(scope: Construct, id: string, props: StackProps) {
    super(scope, id, props);

    const vpcId = this.node.getContext('vpcId') as string;
    const subnetIds = String(this.node.getContext('subnetIds')).split(',');
    const azs = String(this.node.getContext('azs')).split(',');
    const vpc = ec2.Vpc.fromVpcAttributes(this, 'Vpc', { vpcId, availabilityZones: azs, privateSubnetIds: subnetIds });

    const cluster = new ecs.Cluster(this, 'Cluster', { vpc, clusterName: 'ignite-spike' });
    const namespace = new sd.PrivateDnsNamespace(this, 'Namespace', { name: 'ignite-spike.local', vpc });

    const sg = new ec2.SecurityGroup(this, 'Sg', { vpc, description: 'Ignite study: discovery and communication between the nodes' });
    // Runs 1 and 2 opened only 47500 and 47100 (the ports of tak-infra issue #8). TAK's defaults probe a range of 100 ports
    // (igniteNonMulticastDiscoveryPortCount, igniteCommunicationPortCount), and a probe to a port the group does not allow
    // is dropped, not refused. Runs 3 and later open the ranges (context openPortRanges, default true).
    if (this.node.tryGetContext('openPortRanges') === 'false') {
      sg.addIngressRule(sg, ec2.Port.tcp(47500), 'Ignite discovery from the group');
      sg.addIngressRule(sg, ec2.Port.tcp(47100), 'Ignite communication from the group');
    } else {
      sg.addIngressRule(sg, ec2.Port.tcpRange(47500, 47600), 'Ignite discovery range from the group');
      sg.addIngressRule(sg, ec2.Port.tcpRange(47100, 47200), 'Ignite communication range from the group');
    }

    const logGroup = new logs.LogGroup(this, 'Logs', {
      logGroupName: '/ignite-spike', retention: logs.RetentionDays.ONE_WEEK, removalPolicy: RemovalPolicy.DESTROY,
    });
    const image = ecs.ContainerImage.fromAsset(path.join(__dirname, '..', '..', 'docker'));
    const host = 'ignite.ignite-spike.local';
    const environment = {
      DISCOVERY_HOST: host,
      DISCOVERY_ADDR: `${host}:47500..47600`,
      FAILURE_DETECTION_MS: this.node.tryGetContext('failureDetectionMs') ?? '600000', // TAKIgniteConfig.xsd default: 600 s
      WAIT_FOR_OWN_ADDRESS: this.node.tryGetContext('waitForOwnAddress') ?? '1',
    };

    const serverDef = new ecs.FargateTaskDefinition(this, 'ServerDef', { cpu: 1024, memoryLimitMiB: 2048 });
    serverDef.addContainer('ignite', {
      image, environment, stopTimeout: Duration.seconds(30),
      logging: ecs.LogDrivers.awsLogs({ logGroup, streamPrefix: 'server' }),
    });
    const service = new ecs.FargateService(this, 'Server', {
      cluster, taskDefinition: serverDef, serviceName: 'ignite', desiredCount: 2,
      securityGroups: [sg], vpcSubnets: { subnets: vpc.privateSubnets }, assignPublicIp: false,
      enableExecuteCommand: true, minHealthyPercent: 0, maxHealthyPercent: 200,
      cloudMapOptions: { name: 'ignite', cloudMapNamespace: namespace, dnsRecordType: sd.DnsRecordType.A, dnsTtl: Duration.seconds(10) },
    });

    const clientDef = new ecs.FargateTaskDefinition(this, 'ClientDef', { cpu: 512, memoryLimitMiB: 1024 });
    clientDef.addContainer('client', {
      image, environment, entryPoint: ['/opt/study/client.sh'],
      logging: ecs.LogDrivers.awsLogs({ logGroup, streamPrefix: 'client' }),
    });

    new CfnOutput(this, 'ClusterName', { value: cluster.clusterName });
    new CfnOutput(this, 'ServiceName', { value: service.serviceName });
    new CfnOutput(this, 'ClientTaskDefinition', { value: clientDef.family });
    new CfnOutput(this, 'SecurityGroupId', { value: sg.securityGroupId });
    new CfnOutput(this, 'NamespaceId', { value: namespace.namespaceId });
  }
}
