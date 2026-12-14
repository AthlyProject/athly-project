import { Controller, Get, Post, Put, Delete, Body, Param, UseGuards } from '@nestjs/common';
import { ApiTags, ApiOkResponse, ApiCreatedResponse, ApiBearerAuth } from '@nestjs/swagger';
import { WeeklyGoalsService } from './weekly-goals.service';
import { CreateWeeklyGoalDto } from './dto/create-weekly-goal.dto';
import { UpdateWeeklyGoalDto } from './dto/update-weekly-goal.dto';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { SubscriptionGuard } from '../billing/subscription.guard';
import { AdminEmailGuard } from '../auth/guards/admin-email.guard';
import { CurrentUser } from '../auth/decorators/current-user-rest.decorator';
import { UserModel } from '../users/models/user.model';
import { WeeklyGoalModel } from './models/weekly-goal.model';
import { AdminWeeklyReportModel } from './models/admin-weekly-report.model';

@ApiTags('weekly-goals')
@ApiBearerAuth()
@Controller('weekly-goals')
@UseGuards(JwtAuthGuard, SubscriptionGuard)
export class WeeklyGoalsController {
  constructor(private readonly weeklyGoalsService: WeeklyGoalsService) {}

  @Get('training-plan/:trainingPlanId')
  @ApiOkResponse({ type: WeeklyGoalModel, isArray: true })
  getWeeklyGoalsByTrainingPlan(
    @CurrentUser() user: UserModel,
    @Param('trainingPlanId') trainingPlanId: string,
  ): Promise<WeeklyGoalModel[]> {
    return this.weeklyGoalsService.getWeeklyGoalsByTrainingPlan(user.id, trainingPlanId);
  }

  @Get(':uuid')
  @ApiOkResponse({ type: WeeklyGoalModel })
  getWeeklyGoalById(
    @CurrentUser() user: UserModel,
    @Param('uuid') uuid: string,
  ): Promise<WeeklyGoalModel | null> {
    return this.weeklyGoalsService.getWeeklyGoalById(user.id, uuid);
  }

  @Get(':uuid/admin-report')
  @UseGuards(AdminEmailGuard)
  @ApiOkResponse({ type: AdminWeeklyReportModel })
  getAdminReport(
    @CurrentUser() user: UserModel,
    @Param('uuid') uuid: string,
  ): Promise<AdminWeeklyReportModel> {
    return this.weeklyGoalsService.getAdminReport(user.id, uuid);
  }

  @Post()
  @ApiCreatedResponse({ type: WeeklyGoalModel })
  createWeeklyGoal(
    @CurrentUser() user: UserModel,
    @Body() input: CreateWeeklyGoalDto,
  ): Promise<WeeklyGoalModel> {
    return this.weeklyGoalsService.createWeeklyGoal(user.id, input);
  }

  @Put(':uuid')
  @ApiOkResponse({ type: WeeklyGoalModel })
  updateWeeklyGoal(
    @CurrentUser() user: UserModel,
    @Param('uuid') uuid: string,
    @Body() input: UpdateWeeklyGoalDto,
  ): Promise<WeeklyGoalModel> {
    return this.weeklyGoalsService.updateWeeklyGoal(user.id, uuid, input);
  }

  @Delete(':uuid')
  @ApiOkResponse()
  deleteWeeklyGoal(@CurrentUser() user: UserModel, @Param('uuid') uuid: string): Promise<void> {
    return this.weeklyGoalsService.deleteWeeklyGoal(user.id, uuid);
  }
}
