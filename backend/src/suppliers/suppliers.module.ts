import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import {
  Godown,
  GodownItem,
  GodownItemSchema,
  GodownPayment,
  GodownPaymentSchema,
  GodownSchema,
} from '../godowns/godown.schema.js';
import {
  ExpensePayment,
  ExpensePaymentSchema,
  Material,
  MaterialSchema,
  Project,
  ProjectSchema,
} from '../projects/project.schema.js';
import { Supplier, SupplierPayment, SupplierPaymentSchema, SupplierSchema } from './supplier.schema.js';
import { SuppliersController } from './suppliers.controller.js';
import { SuppliersService } from './suppliers.service.js';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: Supplier.name, schema: SupplierSchema },
      { name: SupplierPayment.name, schema: SupplierPaymentSchema },
      { name: Godown.name, schema: GodownSchema },
      { name: GodownItem.name, schema: GodownItemSchema },
      { name: GodownPayment.name, schema: GodownPaymentSchema },
      { name: Project.name, schema: ProjectSchema },
      { name: Material.name, schema: MaterialSchema },
      { name: ExpensePayment.name, schema: ExpensePaymentSchema },
    ]),
  ],
  controllers: [SuppliersController],
  providers: [SuppliersService],
})
export class SuppliersModule {}
