import { Module } from '@nestjs/common';
import { WorkerProfileService } from './worker-profile.service.js';
import { WorkerProfileController } from './worker-profile.controller.js';
import { StorageModule } from '../storage/storage.module.js';

@Module({
  imports: [StorageModule],
  controllers: [WorkerProfileController],
  providers: [WorkerProfileService],
  exports: [WorkerProfileService],
})
export class WorkerProfileModule {}
