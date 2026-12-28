import * as cdk from 'aws-cdk-lib';
import { Match, Template } from 'aws-cdk-lib/assertions';
import { DnsStack } from '../lib/dns-stack';

const zoneName = 'mybinder.tamago.studio';
const template = Template.fromStack(
  new DnsStack(new cdk.App(), 'MyBinderDns', { env: { account: '148592180258', region: 'us-east-1' }, zoneName }),
);

describe('DNS stack', () => {
  test('one zone, kept if the stack goes', () => {
    template.resourceCountIs('AWS::Route53::HostedZone', 1);
    template.hasResource('AWS::Route53::HostedZone', {
      Properties: { Name: `${zoneName}.` },
      DeletionPolicy: 'Retain',
      UpdateReplacePolicy: 'Retain',
    });
  });

  test('the website, API, sign-in, certificate and email records', () => {
    template.resourceCountIs('AWS::Route53::RecordSet', 8);
    const record = (name: string, type: string, values: unknown) =>
      template.hasResourceProperties('AWS::Route53::RecordSet', { Name: `${name}.`, Type: type, ResourceRecords: values });
    record(zoneName, 'A', ['185.199.108.153', '185.199.109.153', '185.199.110.153', '185.199.111.153']);
    record(zoneName, 'CAA', ['0 issue "letsencrypt.org"', '0 issue "amazon.com"']);
    record(`api.${zoneName}`, 'A', ['52.54.235.68']);
    record(`auth.${zoneName}`, 'CNAME', ['djwfwo3rr3u7c.cloudfront.net']);
    record(`_d13ff02fc12ed91718a918ec0932498a.auth.${zoneName}`, 'CNAME', [
      '_6ede965eee147b719af603b39a70bb07.wzccmgtwzk.acm-validations.aws',
    ]);
    for (const token of ['jdtpdgaoriu22d4vev5hbf7mk5hcobvp', '35bt4gapzikxq6qoqz4vfbspob5uus5a', 'ym35mksvcmsoraaczmxldrpffdvlon3d']) {
      record(`${token}._domainkey.${zoneName}`, 'CNAME', [`${token}.dkim.amazonses.com`]);
    }
  });

  test('outputs the name servers for the tamago.studio zone', () => {
    template.hasOutput('NameServers', { Value: Match.anyValue() });
  });
});
