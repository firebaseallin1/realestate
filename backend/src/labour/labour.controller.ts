import { Body, Controller, Delete, Get, Param, Patch, Post, Put } from '@nestjs/common';
import { CurrentUser } from '../auth/current-user.decorator.js';
import { Roles } from '../auth/roles.decorator.js';
import { UserRole } from '../users/user.schema.js';
import type { UserDocument } from '../users/user.schema.js';
import { AddLabourPaymentDto, SaveAttendanceDto, SaveContractorDto, SaveWorkerDto } from './dto/labour.dto.js';
import { LabourService } from './labour.service.js';

/**
 * Admins and Site Managers keep the workers and contractors and pay them.
 * A Site Incharge marks attendance for their own houses, which the service
 * checks. Sales have no access.
 */
@Controller('labour')
@Roles(UserRole.admin, UserRole.siteManager, UserRole.siteIncharge)
export class LabourController {
  constructor(private readonly labour: LabourService) {}

  @Get()
  list(@CurrentUser() me: UserDocument) {
    return this.labour.list(me);
  }

  @Post('workers')
  @Roles(UserRole.admin, UserRole.siteManager)
  addWorker(@Body() dto: SaveWorkerDto, @CurrentUser() me: UserDocument) {
    return this.labour.addWorker(dto, me);
  }

  @Patch('workers/:id')
  @Roles(UserRole.admin, UserRole.siteManager)
  updateWorker(@Param('id') id: string, @Body() dto: SaveWorkerDto, @CurrentUser() me: UserDocument) {
    return this.labour.updateWorker(id, dto, me);
  }

  @Post('contractors')
  @Roles(UserRole.admin, UserRole.siteManager)
  addContractor(@Body() dto: SaveContractorDto, @CurrentUser() me: UserDocument) {
    return this.labour.addContractor(dto, me);
  }

  @Patch('contractors/:id')
  @Roles(UserRole.admin, UserRole.siteManager)
  updateContractor(@Param('id') id: string, @Body() dto: SaveContractorDto, @CurrentUser() me: UserDocument) {
    return this.labour.updateContractor(id, dto, me);
  }

  @Post('attendance')
  mark(@Body() dto: SaveAttendanceDto, @CurrentUser() me: UserDocument) {
    return this.labour.saveAttendance(null, dto, me);
  }

  @Put('attendance/:id')
  change(@Param('id') id: string, @Body() dto: SaveAttendanceDto, @CurrentUser() me: UserDocument) {
    return this.labour.saveAttendance(id, dto, me);
  }

  @Delete('attendance/:id')
  remove(@Param('id') id: string, @CurrentUser() me: UserDocument) {
    return this.labour.deleteAttendance(id, me);
  }

  @Post('payments')
  @Roles(UserRole.admin, UserRole.siteManager)
  pay(@Body() dto: AddLabourPaymentDto, @CurrentUser() me: UserDocument) {
    return this.labour.addPayment(dto, me);
  }
}
