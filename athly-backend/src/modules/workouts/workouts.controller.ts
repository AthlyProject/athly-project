import { Controller, Get, Post, Put, Patch, Body, Param, UseGuards } from '@nestjs/common';
import { ApiTags, ApiOkResponse, ApiCreatedResponse, ApiBearerAuth } from '@nestjs/swagger';
import { WorkoutPlanningContextDto } from '../ai-planner/dto/planner-health-context.dto';
import { WorkoutsService } from './workouts.service';
import { SubmitWorkoutFeedbackDto } from './dto/submit-workout-feedback.dto';
import { CompleteWorkoutDto } from './dto/complete-workout.dto';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { SubscriptionGuard } from '../billing/subscription.guard';
import { CurrentUser } from '../auth/decorators/current-user-rest.decorator';
import { UserModel } from '../users/models/user.model';
import { UpdateWorkoutDto } from './dto/workout-update.dto';
import { CreateWorkoutDto } from './dto/create-workout.dto';
import { WorkoutModel, WorkoutFeedbackModel } from './models/workout.model';

@ApiTags('workouts')
@ApiBearerAuth()
@Controller('workouts')
@UseGuards(JwtAuthGuard, SubscriptionGuard)
export class WorkoutsController {
  constructor(private readonly workoutsService: WorkoutsService) {}

  @Get('today')
  @ApiOkResponse({ type: WorkoutModel })
  todayWorkout(@CurrentUser() user: UserModel): Promise<WorkoutModel | null> {
    return this.workoutsService.getTodayWorkout(user.id);
  }

  @Get('history')
  @ApiOkResponse({ type: WorkoutModel, isArray: true })
  workoutHistory(@CurrentUser() user: UserModel): Promise<WorkoutModel[]> {
    return this.workoutsService.getWorkoutHistory(user.id);
  }

  @Post()
  @ApiCreatedResponse({ type: WorkoutModel })
  createWorkout(
    @CurrentUser() user: UserModel,
    @Body() input: CreateWorkoutDto,
  ): Promise<WorkoutModel> {
    return this.workoutsService.createWorkout(user.id, input);
  }

  @Get('training-plan/:trainingPlanId')
  @ApiOkResponse({ type: WorkoutModel, isArray: true })
  workoutsByTrainingPlan(
    @CurrentUser() user: UserModel,
    @Param('trainingPlanId') trainingPlanId: string,
  ): Promise<WorkoutModel[]> {
    return this.workoutsService.getWorkoutsByTrainingPlan(user.id, trainingPlanId);
  }

  @Get(':id')
  @ApiOkResponse({ type: WorkoutModel })
  workout(@CurrentUser() user: UserModel, @Param('id') id: string): Promise<WorkoutModel | null> {
    return this.workoutsService.getWorkoutById(user.id, id);
  }

  @Post(':workoutId/feedback')
  @ApiCreatedResponse({ type: WorkoutFeedbackModel })
  submitWorkoutFeedback(
    @CurrentUser() user: UserModel,
    @Param('workoutId') workoutId: string,
    @Body() input: SubmitWorkoutFeedbackDto,
  ): Promise<WorkoutFeedbackModel> {
    return this.workoutsService.submitWorkoutFeedback(user.id, workoutId, input);
  }

  @Patch(':workoutId/complete')
  @ApiOkResponse({ type: WorkoutModel })
  completeWorkout(
    @CurrentUser() user: UserModel,
    @Param('workoutId') workoutId: string,
    @Body() input?: CompleteWorkoutDto,
  ): Promise<WorkoutModel> {
    return this.workoutsService.completeWorkout(user.id, workoutId, input);
  }

  @Patch(':workoutId/skip')
  @ApiOkResponse({ type: WorkoutModel })
  skipWorkout(
    @CurrentUser() user: UserModel,
    @Param('workoutId') workoutId: string,
    @Body() input?: WorkoutPlanningContextDto,
  ): Promise<WorkoutModel> {
    return this.workoutsService.skipWorkout(user.id, workoutId, input);
  }

  /**
   * Desfaz a conclusão de um treino: volta para `scheduled` e limpa a corrida vinculada,
   * as métricas reais, os detalhes de execução e o feedback. Libera o `appleHealthWorkoutUUID`
   * (índice único) para ser vinculado de novo — ao mesmo treino ou a outro.
   */
  @Patch(':workoutId/uncomplete')
  @ApiOkResponse({ type: WorkoutModel })
  uncompleteWorkout(
    @CurrentUser() user: UserModel,
    @Param('workoutId') workoutId: string,
  ): Promise<WorkoutModel> {
    return this.workoutsService.uncompleteWorkout(user.id, workoutId);
  }

  @Put(':workoutId')
  @ApiOkResponse({ type: WorkoutModel })
  updateWorkout(
    @CurrentUser() user: UserModel,
    @Param('workoutId') workoutId: string,
    @Body() input: UpdateWorkoutDto,
  ): Promise<WorkoutModel> {
    return this.workoutsService.updateWorkout(user.id, workoutId, input);
  }
}
