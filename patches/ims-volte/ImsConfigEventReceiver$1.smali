.class Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;
.super Ljava/lang/Object;
.source "ImsConfigEventReceiver.java"

# interfaces
.implements Ljava/lang/Runnable;


# annotations
.annotation system Ldalvik/annotation/EnclosingMethod;
    value = Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;->setVoiceDomainSetting(Landroid/content/Context;I)V
.end annotation

.annotation system Ldalvik/annotation/InnerClass;
    accessFlags = 0x0
    name = null
.end annotation


# instance fields
.field final synthetic this$0:Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;

.field final synthetic val$context:Landroid/content/Context;

.field final synthetic val$phoneId:I


# direct methods
.method constructor <init>(Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;Landroid/content/Context;I)V
    .registers 4
    .param p1, "this$0"    # Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;
    .annotation system Ldalvik/annotation/MethodParameters;
        accessFlags = {
            0x8010,
            0x1010,
            0x1010
        }
        names = {
            null,
            null,
            null
        }
    .end annotation

    .annotation system Ldalvik/annotation/Signature;
        value = {
            "()V"
        }
    .end annotation

    .line 352
    iput-object p1, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->this$0:Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;

    iput-object p2, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$context:Landroid/content/Context;

    iput p3, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$phoneId:I

    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    return-void
.end method


# virtual methods
.method public run()V
    .registers 10

    .line 354
    iget-object v0, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$context:Landroid/content/Context;

    iget v1, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$phoneId:I

    invoke-static {v0, v1}, Lcom/mediatek/ims/config/internal/ImsConfigUtils;->getActiveSubIdForPhoneId(Landroid/content/Context;I)I

    move-result v0

    .line 355
    .local v0, "subId":I
    invoke-static {v0}, Landroid/telephony/SubscriptionManager;->isValidSubscriptionId(I)Z

    move-result v1

    if-nez v1, :cond_f

    .line 356
    return-void

    .line 359
    :cond_f
    iget-object v1, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$context:Landroid/content/Context;

    const-string v2, "moto_voice_domain_pref_ignore_bool"

    iget v3, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$phoneId:I

    invoke-static {v1, v2, v3}, Lcom/mediatek/ims/config/internal/ImsConfigUtils;->getBooleanCarrierConfig(Landroid/content/Context;Ljava/lang/String;I)Z

    move-result v1

    if-eqz v1, :cond_27

    .line 362
    iget-object v1, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->this$0:Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;

    invoke-static {v1}, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;->-$$Nest$fgetmLogTag(Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;)Ljava/lang/String;

    move-result-object v1

    const-string v2, "SetVoiceDomainSetting invalid"

    invoke-static {v1, v2}, Landroid/telephony/Rlog;->i(Ljava/lang/String;Ljava/lang/String;)I

    .line 363
    return-void

    .line 366
    :cond_27
    iget-object v1, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$context:Landroid/content/Context;

    iget v2, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$phoneId:I

    invoke-static {v1, v2}, Lcom/mediatek/ims/config/internal/ImsConfigUtils;->isVolteEnabledByPlatform(Landroid/content/Context;I)Z

    move-result v1

    const/4 v2, 0x0

    if-nez v1, :cond_3f

    iget-object v1, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$context:Landroid/content/Context;

    iget v3, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->val$phoneId:I

    .line 367
    invoke-static {v1, v3}, Lcom/mediatek/ims/config/internal/ImsConfigUtils;->isWfcEnabledByPlatform(Landroid/content/Context;I)Z

    move-result v1

    if-eqz v1, :cond_3d

    goto :goto_3f

    :cond_3d
    move v1, v2

    goto :goto_40

    :cond_3f
    :goto_3f
    const/4 v1, 0x1

    .line 368
    .local v1, "bEnabled":Z
    :goto_40
    if-eqz v1, :cond_44

    const/4 v2, 0x3

    goto :goto_45

    .line 369
    :cond_44
    nop

    :goto_45
    nop

    .line 371
    .local v2, "voiceDomain":I
    iget-object v4, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->this$0:Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;

    invoke-static {v4}, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;->-$$Nest$fgetmRilAdapter(Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;)Lcom/mediatek/ims/ril/ImsCommandsInterface;

    move-result-object v5

    const/4 v6, 0x0

    invoke-interface {v5, v2, v6}, Lcom/mediatek/ims/ril/ImsCommandsInterface;->setVoiceDomainPreference(ILandroid/os/Message;)V

    # OEM raw path (stock-identical): AT+CEVDP=<mtk>\0 via the modem radioex service, AIDL or HIDL
    iget-object v4, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->this$0:Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;

    invoke-static {v4}, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;->-$$Nest$fgetmRilAdapter(Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;)Lcom/mediatek/ims/ril/ImsCommandsInterface;

    move-result-object v4

    check-cast v4, Lcom/mediatek/ims/ril/ImsRILAdapter;

    const/4 v5, 0x3

    const/4 v6, 0x0

    invoke-virtual {v4, v5, v6}, Lcom/mediatek/ims/ril/ImsRILAdapter;->getMtkRadioExServiceProxy(ILandroid/os/Message;)Lcom/mediatek/ims/ril/MtkRadioExServiceProxy;

    move-result-object v4

    check-cast v4, Lcom/mediatek/ims/ril/MtkRadioExModemProxy;

    invoke-virtual {v4}, Lcom/mediatek/ims/ril/MtkRadioExModemProxy;->isEmpty()Z

    move-result v5

    if-nez v5, :vdp_skip

    # build "AT+CEVDP=" + value as byte[] + trailing NUL
    new-instance v5, Ljava/lang/StringBuilder;

    invoke-direct {v5}, Ljava/lang/StringBuilder;-><init>()V

    const-string v6, "AT+CEVDP="

    invoke-virtual {v5, v6}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    if-eqz v2, :vdp_zero

    const/4 v6, 0x4

    goto :vdp_val

    :vdp_zero
    const/4 v6, 0x1

    :vdp_val
    nop

    invoke-virtual {v5, v6}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;

    move-result-object v5

    invoke-virtual {v5}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

    move-result-object v5

    invoke-virtual {v5}, Ljava/lang/String;->getBytes()[B

    move-result-object v5

    # AIDL path first
    invoke-virtual {v4}, Lcom/mediatek/ims/ril/MtkRadioExModemProxy;->getAidl()Lvendor/mediatek/hardware/mtkradioex/modem/IMtkRadioExModem;

    move-result-object v6

    if-nez v6, :vdp_aidl

    # HIDL fallback: box the byte[] into ArrayList<Byte>
    invoke-virtual {v4}, Lcom/mediatek/ims/ril/MtkRadioExServiceProxy;->getHidl()Landroid/hidl/base/V1_0/IBase;

    move-result-object v6

    if-eqz v6, :vdp_skip

    check-cast v6, Lvendor/mediatek/hardware/mtkradioex/V3_0/IMtkRadioEx;

    new-instance v7, Ljava/util/ArrayList;

    invoke-direct {v7}, Ljava/util/ArrayList;-><init>()V

    const/4 v0, 0x0

    :vdp_loop
    array-length v1, v5

    if-ge v0, v1, :vdp_end

    aget-byte v1, v5, v0

    invoke-static {v1}, Ljava/lang/Byte;->valueOf(B)Ljava/lang/Byte;

    move-result-object v1

    invoke-virtual {v7, v1}, Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z

    add-int/lit8 v0, v0, 0x1

    goto :vdp_loop

    :vdp_end
    const/16 v1, 0x3e8

    invoke-interface {v6, v1, v7}, Lvendor/mediatek/hardware/mtkradioex/V3_0/IMtkRadioEx;->sendRequestRaw(ILjava/util/ArrayList;)V

    goto :vdp_skip

    :vdp_aidl
    const/4 v7, 0x0

    invoke-interface {v6, v7, v5, v7}, Lvendor/mediatek/hardware/mtkradioex/modem/IMtkRadioExModem;->sendRequestRaw(I[BI)V

    :vdp_skip
    nop

    .line 372
    const/4 v4, 0x0

    if-eq v2, v4, :cond_6c

    .line 373
    iget-object v4, p0, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver$1;->this$0:Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;

    invoke-static {v4}, Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;->-$$Nest$fgetmLogTag(Lcom/mediatek/ims/config/internal/ImsConfigEventReceiver;)Ljava/lang/String;

    move-result-object v4

    new-instance v5, Ljava/lang/StringBuilder;

    invoke-direct {v5}, Ljava/lang/StringBuilder;-><init>()V

    const-string v6, "SetVoiceDomainSetting "

    invoke-virtual {v5, v6}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    move-result-object v5

    invoke-virtual {v5, v2}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;

    move-result-object v5

    invoke-virtual {v5}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

    move-result-object v5

    invoke-static {v4, v5}, Landroid/telephony/Rlog;->i(Ljava/lang/String;Ljava/lang/String;)I

    .line 376
    :cond_6c
    return-void
.end method
