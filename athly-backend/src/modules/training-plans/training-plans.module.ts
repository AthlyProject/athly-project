import { BillingModule } from '../billing/billing.module';
import { Module } from '@nestjs/common';
import { TrainingPlansService } from './training-plans.service';
import { TrainingPlansController } from './training-plans.controller';
import { TrainingReportModule } from '../training-report/training-report.module';

@Module({
  imports: [BillingModule, TrainingReportModule],
  controllers: [TrainingPlansController],
  providers: [TrainingPlansService],
  exports: [TrainingPlansService],
})
export class TrainingPlansModule {}
