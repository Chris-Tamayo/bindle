import * as cdk from 'aws-cdk-lib';
import * as route53 from 'aws-cdk-lib/aws-route53';
import { Construct } from 'constructs';

export interface DnsStackProps extends cdk.StackProps {
  /** The name this account answers for, handed over by the tamago.studio zone. */
  readonly zoneName: string;
}

/**
 * MyBinder's own DNS. tamago.studio belongs to another app's AWS account, which
 * only points mybinder.tamago.studio at this zone's name servers. Everything
 * under mybinder.tamago.studio is set here and nowhere else.
 *
 * The values are written out rather than read from the other stacks, so a
 * change there can't be blocked by, or quietly change, live DNS.
 */
export class DnsStack extends cdk.Stack {
  constructor(scope: Construct, id: string, props: DnsStackProps) {
    super(scope, id, { ...props, terminationProtection: true });
    const ttl = cdk.Duration.minutes(5);

    // Kept if the stack goes: a new zone gets new name servers, and MyBinder
    // would be offline until the other account pointed at them.
    const zone = new route53.PublicHostedZone(this, 'Zone', { zoneName: props.zoneName });
    zone.applyRemovalPolicy(cdk.RemovalPolicy.RETAIN);

    // Website: GitHub Pages. A records, not a CNAME: GitHub's CAA would stop
    // Amazon renewing the sign-in certificate.
    new route53.ARecord(this, 'Website', {
      zone, ttl,
      target: route53.RecordTarget.fromIpAddresses('185.199.108.153', '185.199.109.153', '185.199.110.153', '185.199.111.153'),
    });
    new route53.CaaRecord(this, 'CertificateAuthorities', {
      zone, ttl,
      values: ['letsencrypt.org', 'amazon.com'].map((value) => ({ flag: 0, tag: route53.CaaTag.ISSUE, value })),
    });

    // MyBinder > ServerPublicIp.
    new route53.ARecord(this, 'Api', {
      zone, ttl, recordName: 'api', target: route53.RecordTarget.fromIpAddresses('52.54.235.68'),
    });

    // MyBinderAuthDev > CustomDomainTarget, and its certificate's renewal check.
    new route53.CnameRecord(this, 'SignIn', {
      zone, ttl, recordName: 'auth', domainName: 'djwfwo3rr3u7c.cloudfront.net',
    });
    new route53.CnameRecord(this, 'SignInCertificate', {
      zone, ttl,
      recordName: '_d13ff02fc12ed91718a918ec0932498a.auth',
      domainName: '_6ede965eee147b719af603b39a70bb07.wzccmgtwzk.acm-validations.aws',
    });

    // MyBinderAuthDev > DkimRecord1-3: signs the sign-in emails.
    ['jdtpdgaoriu22d4vev5hbf7mk5hcobvp', '35bt4gapzikxq6qoqz4vfbspob5uus5a', 'ym35mksvcmsoraaczmxldrpffdvlon3d'].forEach(
      (token, i) =>
        new route53.CnameRecord(this, `Dkim${i + 1}`, {
          zone, ttl, recordName: `${token}._domainkey`, domainName: `${token}.dkim.amazonses.com`,
        }),
    );

    new cdk.CfnOutput(this, 'NameServers', {
      value: cdk.Fn.join(' ', zone.hostedZoneNameServers!),
      description: `NS record for ${props.zoneName} in the tamago.studio zone`,
    });
  }
}
