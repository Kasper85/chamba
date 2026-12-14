import { Injectable, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { PrismaClient } from '@prisma/client';

@Injectable()
export class PrismaService extends PrismaClient implements OnModuleInit, OnModuleDestroy {
  constructor() {
    // El DNI declarado solo lo ve su dueño: las consultas propias lo piden con
    // `omit: { dni: false }`; en el resto (ofertas, chambas, disputas) no sale.
    super({ omit: { workerProfile: { dni: true } } });
  }

  async onModuleInit() {
    await this.$connect();
  }

  async onModuleDestroy() {
    await this.$disconnect();
  }
}
