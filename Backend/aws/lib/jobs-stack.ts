import * as path from 'node:path';
import * as cdk from 'aws-cdk-lib';
import * as cloudwatch from 'aws-cdk-lib/aws-cloudwatch';
import * as cwActions from 'aws-cdk-lib/aws-cloudwatch-actions';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import { NodejsFunction, OutputFormat } from 'aws-cdk-lib/aws-lambda-nodejs';
import * as logs from 'aws-cdk-lib/aws-logs';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as scheduler from 'aws-cdk-lib/aws-scheduler';
import * as targets from 'aws-cdk-lib/aws-scheduler-targets';
import * as sns from 'aws-cdk-lib/aws-sns';
import { Construct } from 'constructs';
import type { IngestEvent } from '../lambda/ingest';

export interface JobsStackProps extends cdk.StackProps {
  readonly apiDomain: string;
  /** SSM parameter where the server keeps the token that may write the catalog. */
  readonly serviceTokenParameter: string;
  /** Served by the API at /storage/v1/object/public/. */
  readonly publicFiles: s3.IBucket;
  readonly alerts: sns.ITopic;
}

type Job = Omit<IngestEvent, 'time'> & { readonly id: string; readonly cron: scheduler.CronOptionsWithTimezone };

const FUNCTIONS = path.join(__dirname, '..', '..', 'supabase', 'functions');

/**
 * The catalog jobs: the ingest functions as Lambdas, outside the VPC (they
 * write through the API), on the same UTC times pg_cron used on Supabase.
 */
export class JobsStack extends cdk.Stack {
  constructor(scope: Construct, id: string, private readonly props: JobsStackProps) {
    super(scope, id, props);

    this.job('ingest-tcgdex', [
      { id: 'Rotation0', query: 'lang=en&rotate=3&parts=3&part=0', cron: { hour: '5', minute: '0' } },
      { id: 'Rotation1', query: 'lang=en&rotate=3&parts=3&part=1', cron: { hour: '5', minute: '10' } },
      { id: 'Rotation2', query: 'lang=en&rotate=3&parts=3&part=2', cron: { hour: '5', minute: '20' } },
      { id: 'NewestSets', query: 'lang=en&recent=3', cron: { hour: '6', minute: '0' } },
      {
        id: 'Prices',
        query: 'prices=1&lang=en&limit=3',
        slot: { param: 'slot', startHour: 7, step: 1 },
        cron: { hour: '7-13', minute: '0/5' },
      },
    ]);
    this.job('ingest-tcgplayer', [
      { id: 'Rotation0', query: 'lang=ja&rotate=10&parts=2&part=0', cron: { hour: '5', minute: '30' } },
      { id: 'Rotation1', query: 'lang=ja&rotate=10&parts=2&part=1', cron: { hour: '5', minute: '40' } },
      { id: 'Pictures', query: 'lang=en&images=1&rotate=10', cron: { hour: '5', minute: '50' } },
      { id: 'Extras', query: 'lang=en&extras=1', cron: { hour: '5', minute: '50' } },
      { id: 'LinkedPrices', query: 'lang=en&linked=1', cron: { hour: '6', minute: '5' } },
      { id: 'NewestSets', query: 'lang=ja&recent=5', cron: { hour: '6', minute: '15' } },
      { id: 'NewestPictures', query: 'lang=en&images=1&recent=10', cron: { hour: '6', minute: '15' } },
      {
        id: 'Prices',
        query: 'lang=ja&prices=1&limit=25',
        slot: { param: 'offset', startHour: 7, step: 25 },
        cron: { hour: '7-8', minute: '0/5' },
      },
    ]);
    const pictures = this.job('sync-set-images', [
      { id: 'English', query: 'lang=en', cron: { weekDay: 'MON', hour: '7', minute: '10' } },
      { id: 'Japanese', query: 'lang=ja', cron: { weekDay: 'MON', hour: '7', minute: '10' } },
    ]);
    props.publicFiles.grantPut(pictures, 'set-images/*');
    this.job('health', []); // run by hand: what the catalog is missing
  }

  private job(name: string, jobs: Job[]): lambda.Function {
    const id = name.split('-').map((word) => word[0].toUpperCase() + word.slice(1)).join('');
    const fn = new NodejsFunction(this, id, {
      functionName: `mybinder-${name}`,
      entry: path.join(__dirname, '..', 'lambda', 'ingest', 'index.ts'),
      projectRoot: path.join(__dirname, '..'),
      depsLockFilePath: path.join(__dirname, '..', 'package-lock.json'),
      runtime: lambda.Runtime.NODEJS_22_X,
      architecture: lambda.Architecture.ARM_64,
      timeout: cdk.Duration.minutes(10),
      memorySize: 1024,
      retryAttempts: 1,
      environment: {
        SUPABASE_URL: `https://${this.props.apiDomain}`,
        SERVICE_TOKEN_PARAMETER: this.props.serviceTokenParameter,
        PUBLIC_FILES_BUCKET: this.props.publicFiles.bucketName,
      },
      logGroup: new logs.LogGroup(this, `${id}Logs`, {
        retention: logs.RetentionDays.ONE_MONTH,
        removalPolicy: cdk.RemovalPolicy.DESTROY,
      }),
      bundling: {
        format: OutputFormat.CJS,
        externalModules: ['@aws-sdk/*'],
        // Only set pictures need the image library, which has native parts.
        nodeModules: name === 'sync-set-images' ? ['imagescript'] : [],
        esbuildArgs: {
          '--alias:ingest-function': path.join(FUNCTIONS, name, 'index.ts'),
        },
      },
    });
    fn.addToRolePolicy(
      new iam.PolicyStatement({
        actions: ['ssm:GetParameter'],
        resources: [this.formatArn({ service: 'ssm', resource: 'parameter', resourceName: this.props.serviceTokenParameter.slice(1) })],
      }),
    );

    for (const { id: jobId, cron, query, slot } of jobs) {
      new scheduler.Schedule(this, `${id}${jobId}`, {
        schedule: scheduler.ScheduleExpression.cron({ ...cron, timeZone: cdk.TimeZone.ETC_UTC }),
        target: new targets.LambdaInvoke(fn, {
          input: scheduler.ScheduleTargetInput.fromObject({
            query,
            ...(slot ? { slot, time: scheduler.ContextAttribute.scheduledTime } : {}),
          }),
        }),
      });
    }

    // One failed run fixes itself the next night; several in an hour is news.
    new cloudwatch.Alarm(this, `${id}Failing`, {
      alarmDescription: `mybinder-${name} failed 3 times in an hour`,
      metric: fn.metricErrors({ period: cdk.Duration.hours(1) }),
      threshold: 3,
      evaluationPeriods: 1,
      comparisonOperator: cloudwatch.ComparisonOperator.GREATER_THAN_OR_EQUAL_TO_THRESHOLD,
      treatMissingData: cloudwatch.TreatMissingData.NOT_BREACHING,
    }).addAlarmAction(new cwActions.SnsAction(this.props.alerts));
    return fn;
  }
}
