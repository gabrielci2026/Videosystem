ALTER TABLE "CallMessage"
ADD COLUMN "clientMessageId" TEXT;

CREATE UNIQUE INDEX "CallMessage_clientMessageId_key"
ON "CallMessage"("clientMessageId");
