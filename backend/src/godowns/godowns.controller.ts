import { Body, Controller, Get, Param, Post } from '@nestjs/common';
import { CurrentUser } from '../auth/current-user.decorator.js';
import { Roles } from '../auth/roles.decorator.js';
import { UserRole } from '../users/user.schema.js';
import type { UserDocument } from '../users/user.schema.js';
import { AddGodownPaymentDto, AddMaterialBillDto, IssueStockDto, SaveMaterialDto } from './dto/godown.dto.js';
import { GodownsService } from './godowns.service.js';

/**
 * Admins and Site Managers buy into a site's godown and pay its suppliers.
 * A Site Incharge sees the godowns of their sites and can take stock for
 * their own houses, which the service checks. Sales have no access.
 */
@Controller('godowns')
@Roles(UserRole.admin, UserRole.siteManager, UserRole.siteIncharge)
export class GodownsController {
  constructor(private readonly godowns: GodownsService) {}

  @Get()
  async list(@CurrentUser() me: UserDocument) {
    return { items: await this.godowns.list(me) };
  }

  @Post(':siteId/purchases')
  @Roles(UserRole.admin, UserRole.siteManager)
  addPurchase(@Param('siteId') siteId: string, @Body() dto: SaveMaterialDto, @CurrentUser() me: UserDocument) {
    return this.godowns.addPurchase(siteId, dto, me);
  }

  @Post(':siteId/bills')
  @Roles(UserRole.admin, UserRole.siteManager)
  addBill(@Param('siteId') siteId: string, @Body() dto: AddMaterialBillDto, @CurrentUser() me: UserDocument) {
    return this.godowns.addBill(siteId, dto, me);
  }

  @Post(':siteId/payments')
  @Roles(UserRole.admin, UserRole.siteManager)
  addPayment(@Param('siteId') siteId: string, @Body() dto: AddGodownPaymentDto, @CurrentUser() me: UserDocument) {
    return this.godowns.addPayment(siteId, dto, me);
  }

  @Post(':siteId/issues')
  issue(@Param('siteId') siteId: string, @Body() dto: IssueStockDto, @CurrentUser() me: UserDocument) {
    return this.godowns.issue(siteId, dto, me);
  }
}
