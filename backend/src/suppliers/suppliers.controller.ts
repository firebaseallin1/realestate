import { Body, Controller, Get, Param, Patch, Post } from '@nestjs/common';
import { CurrentUser } from '../auth/current-user.decorator.js';
import { Roles } from '../auth/roles.decorator.js';
import { UserRole } from '../users/user.schema.js';
import type { UserDocument } from '../users/user.schema.js';
import { PaySupplierDto, SaveSupplierDto } from './dto/supplier.dto.js';
import { SuppliersService } from './suppliers.service.js';

/** Admins and Site Managers keep the suppliers and pay them. */
@Controller('suppliers')
@Roles(UserRole.admin, UserRole.siteManager)
export class SuppliersController {
  constructor(private readonly suppliers: SuppliersService) {}

  @Get()
  list() {
    return this.suppliers.list();
  }

  @Post()
  create(@Body() dto: SaveSupplierDto) {
    return this.suppliers.create(dto);
  }

  @Patch(':id')
  update(@Param('id') id: string, @Body() dto: SaveSupplierDto) {
    return this.suppliers.update(id, dto);
  }

  @Post(':id/payments')
  pay(@Param('id') id: string, @Body() dto: PaySupplierDto, @CurrentUser() me: UserDocument) {
    return this.suppliers.pay(id, dto, me);
  }
}
