import { Module } from '@nestjs/common';
import { WorkoutsService } from './workouts.service';
import { WorkoutsController } from './workouts.controller';

import { AiPlannerModule } from '../ai-planner/ai-planner.module';
import { BillingModule } from '../billing/billing.module';

@Module({
  imports: [BillingModule, AiPlannerModule],
  controllers: [WorkoutsController],
  providers: [WorkoutsService],
})
export class WorkoutsModule {}
