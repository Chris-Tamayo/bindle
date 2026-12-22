import * as cdk from 'aws-cdk-lib';
import { Match, Template } from 'aws-cdk-lib/assertions';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as sns from 'aws-cdk-lib/aws-sns';
import { queryFor } from '../lambda/ingest';
import { JobsStack } from '../lib/jobs-stack';

const env = { account: '148592180258', region: 'us-east-1' };

describe('Jobs stack', () => {
  // No bundling here; `cdk synth` in CI does it.
  const app = new cdk.App({ context: { 'aws:cdk:bundling-stacks': [] } });
  const shared = new cdk.Stack(app, 'Shared', { env });
  const template = Template.fromStack(
    new JobsStack(app, 'Jobs', {
      env,
      apiDomain: 'api.example.com',
      serviceTokenParameter: '/mybinder/api/service-token',
      publicFiles: new s3.Bucket(shared, 'Files'),
      alerts: new sns.Topic(shared, 'Alerts'),
    }),
  );

  test('one Lambda per ingest function, outside the VPC', () => {
    const functions = Object.values(template.findResources('AWS::Lambda::Function'));
    expect(functions.map((f) => f.Properties.FunctionName).sort()).toEqual([
      'mybinder-health', 'mybinder-ingest-tcgdex', 'mybinder-ingest-tcgplayer', 'mybinder-sync-set-images',
    ]);
    for (const fn of functions) expect(fn.Properties.VpcConfig).toBeUndefined();
  });

  test('schedules run in UTC, and slot runs know their time', () => {
    template.resourceCountIs('AWS::Scheduler::Schedule', 14);
    template.allResourcesProperties('AWS::Scheduler::Schedule', { ScheduleExpressionTimezone: 'Etc/UTC' });
    template.hasResourceProperties('AWS::Scheduler::Schedule', {
      ScheduleExpression: 'cron(0/5 7-8 * * ? *)',
      Target: Match.objectLike({ Input: Match.stringLikeRegexp('aws.scheduler.scheduled-time') }),
    });
    template.hasResourceProperties('AWS::Scheduler::Schedule', { ScheduleExpression: 'cron(10 7 ? * MON *)' });
  });
});

describe('Ingest requests', () => {
  const slot = { param: 'offset', startHour: 7, step: 25 };

  test('a plain event is its query', () => {
    expect(queryFor({ query: 'lang=en&recent=3' })).toBe('lang=en&recent=3');
  });

  test('a slot run works out its place from the scheduled time', () => {
    const at = (time: string) => queryFor({ query: 'lang=ja', slot, time });
    expect(at('2026-12-22T07:00:00Z')).toBe('lang=ja&offset=0');
    expect(at('2026-12-22T07:05:00Z')).toBe('lang=ja&offset=25');
    expect(at('2026-12-22T08:55:00Z')).toBe('lang=ja&offset=575');
  });

  test('a slot run without a usable time fails', () => {
    expect(() => queryFor({ slot })).toThrow('needs a time');
    expect(() => queryFor({ slot, time: '2026-12-22T06:55:00Z' })).toThrow('before the first slot');
  });
});
