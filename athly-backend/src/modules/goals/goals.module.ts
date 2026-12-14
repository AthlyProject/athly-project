import { BillingModule } from '../billing/billing.module';
import { AiPlannerModule } from '../ai-planner/ai-planner.module';
import { Module } from '@nestjs/common';
import { GoalsController } from './goals.controller';
import { GoalsService } from './goals.service';
import { PrismaModule } from '../../database/prisma.module';

@Module({
  imports: [BillingModule, PrismaModule, AiPlannerModule],
  controllers: [GoalsController],
  providers: [GoalsService],
  exports: [GoalsService],
})
export class GoalsModule {}
