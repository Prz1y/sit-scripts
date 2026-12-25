#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "sdf/sdf_func.h"
#include "sdf/sdfe_func.h"
#include "sdf/sgd_const.h"
#include "sdf/sdf_blob.h"
#define PIN_PATH "/tmp/csm_usk1_pin_20261028_092744.bin"
#define CIPH_CAP 2048
static int failures=0;
static void api(const char *name, SGD_RV rv){printf("API_RESULT %s RC=0x%08X %s\n",name,rv,rv==0?"PASS":"FAIL");if(rv)failures++;}
static void check(const char *name,int ok){printf("DATA_CHECK %s %s\n",name,ok?"PASS":"FAIL");if(!ok)failures++;}
typedef struct {SGD_UCHAR x[ECCref_MAX_LEN];SGD_UCHAR y[ECCref_MAX_LEN];SGD_UCHAR M[32];SGD_UINT32 L;SGD_UCHAR C[CIPH_CAP];} ECCCipherBuf;
static int load_pin(SGD_UCHAR pin[16]){FILE*f=fopen(PIN_PATH,"rb");if(!f)return 0;size_t n=fread(pin,1,16,f);int extra=fgetc(f);fclose(f);return n==16&&extra==EOF;}
static void destroy_key(SGD_HANDLE s,const char*n,SGD_HANDLE*h){if(*h){SGD_RV r=SDF_DestroyKey(s,*h);api(n,r);*h=NULL;}}
static void compare_handles(SGD_HANDLE s,const char*name,SGD_HANDLE a,SGD_HANDLE b){
 SGD_UCHAR in[16],ca[64],cb[64],plain[64];SGD_UINT32 la=sizeof(ca),lb=sizeof(cb),lp=sizeof(plain);
 for(int i=0;i<16;i++)in[i]=(SGD_UCHAR)(0x30+i);
 if(!a||!b){printf("DATA_CHECK %s FAIL=missing-handle\n",name);failures++;return;}
 SGD_RV ra=SDF_Encrypt(s,a,SGD_SM4_ECB,NULL,in,16,ca,&la);api("SDF_Encrypt(pair-a)",ra);
 SGD_RV rb=SDF_Encrypt(s,b,SGD_SM4_ECB,NULL,in,16,cb,&lb);api("SDF_Encrypt(pair-b)",rb);
 if(!ra&&!rb)check(name,la==lb&&la>0&&memcmp(ca,cb,la)==0);
 if(!ra){SGD_RV rd=SDF_Decrypt(s,b,SGD_SM4_ECB,NULL,ca,la,plain,&lp);api("SDF_Decrypt(pair-check)",rd);if(!rd)check("SESSION_KEY_ROUNDTRIP",lp==16&&memcmp(plain,in,16)==0);}
}
static SGD_RV enum_files(SGD_HANDLE s,SGD_UCHAR *buf,SGD_UINT32 *len,SGD_UINT32 *count){*len=4096;memset(buf,0,4096);*count=0;return SDFE_EnumFile(s,buf,len,count);}
static int contains_bytes(const SGD_UCHAR*b,SGD_UINT32 n,const char*q,SGD_UINT32 qn){if(qn>n)return 0;for(SGD_UINT32 i=0;i+qn<=n;i++)if(!memcmp(b+i,q,qn))return 1;return 0;}
int main(void){
 SGD_HANDLE dev=NULL,s=NULL;SGD_RV rv;SGD_UCHAR pin[16]={0};int created_uek=0,usk_right=0,uek_right=0,file_created=0;SGD_UINT32 uek_idx=0,asym_cap=0,kek2=0,kek2_post=0,usk1=0,usk1_post=0,uek_post=99;SGD_UINT32 files_before=0,files_after=0,file_bytes=0;
 SGD_UCHAR filelist[4096]={0},filelist_after[4096]={0};char test_file[32]={0};SGD_UINT32 filelist_len=0,filelist_after_len=0;
 ECCrefPublicKey extPub,signPub,encPub;ECCrefPrivateKey extPriv;ECCSignature extSig,intSig;
 ECCCipherBuf ipkCipher,epkCipher,envIn,envOut;memset(&extPub,0,sizeof(extPub));memset(&extPriv,0,sizeof(extPriv));memset(&signPub,0,sizeof(signPub));memset(&encPub,0,sizeof(encPub));memset(&extSig,0,sizeof(extSig));memset(&intSig,0,sizeof(intSig));memset(&ipkCipher,0,sizeof(ipkCipher));memset(&epkCipher,0,sizeof(epkCipher));memset(&envIn,0,sizeof(envIn));memset(&envOut,0,sizeof(envOut));
 SGD_HANDLE hRaw=NULL,hIPK=NULL,hISK=NULL,hEPK=NULL,hEPKImported=NULL,hKEK=NULL,hKEKImported=NULL;
 SGD_UCHAR raw[16],sample[32],cipherA[64],cipherB[64],plain[64],mac1[32],mac2[32],iv1[16]={0},iv2[16]={0},mac_data1[32],mac_data2[32],hash[64];SGD_UINT32 ca=sizeof(cipherA),cb=sizeof(cipherB),pl=sizeof(plain),ml1=sizeof(mac1),ml2=sizeof(mac2),hl=sizeof(hash);
 static const SGD_UCHAR msg[]="CSM-01 API direct validation";static const SGD_UCHAR abc[]="abc";
 static const SGD_UCHAR sm3abc[32]={0x66,0xc7,0xf0,0xf4,0x62,0xee,0xed,0xd9,0xd1,0xf2,0xd4,0x6b,0xdc,0x10,0xe4,0xe2,0x41,0x67,0xc4,0x87,0x5c,0xf2,0xf7,0xa2,0x29,0x7d,0xa0,0x2b,0x8f,0x4b,0xa8,0xe0};
 rv=SDF_OpenDevice(&dev);api("SDF_OpenDevice",rv);if(rv)return 2;rv=SDF_OpenSession(dev,&s);api("SDF_OpenSession",rv);if(rv){SDF_CloseDevice(dev);return 2;}
 if(!load_pin(pin)){printf("PRECHECK_PIN_FILE=FAIL\n");failures++;}
 rv=SDFE_GetKEKSlotStatus(s,2,&kek2);printf("PRE_KEK_SLOT_2=%u RC=0x%08X\n",kek2,rv);if(rv||kek2!=1){printf("PRECHECK_KEK2=FAIL\n");failures++;}
 rv=SDFE_GetAsymKeySlotStatus(s,SDFE_USK_SM2,1,&usk1);printf("PRE_USK_SM2_1=%u RC=0x%08X\n",usk1,rv);if(rv||usk1!=1){printf("PRECHECK_USK1=FAIL\n");failures++;}
 rv=SDFE_GetAsymKeySlotCapacity(s,&asym_cap);printf("ASYM_CAP=%u RC=0x%08X\n",asym_cap,rv);if(rv)failures++;
 for(SGD_UINT32 i=asym_cap;i>1;i--){SGD_UINT32 st=99;SGD_UINT32 idx=i-1;rv=SDFE_GetAsymKeySlotStatus(s,SDFE_UEK_SM2,idx,&st);printf("PRE_UEK_SM2_%u=%u RC=0x%08X\n",idx,st,rv);if(rv)failures++;else if(st==0&&!uek_idx)uek_idx=idx;}
 if(!uek_idx){printf("PRECHECK_NO_FREE_UEK=BLOCKED\n");failures++;}else printf("TEMP_UEK_INDEX=%u\n",uek_idx);
 rv=enum_files(s,filelist,&filelist_len,&files_before);printf("PRE_SDFE_EnumFile RC=0x%08X FILES=%u BYTES=%u\n",rv,files_before,filelist_len);if(rv)failures++;
 /* ECC public-key export and internal signing key access. */
 rv=SDF_ExportSignPublicKey_ECC(s,1,&signPub);api("SDF_ExportSignPublicKey_ECC",rv);if(!rv)check("SIGN_PUBKEY_BITS",signPub.bits==256);
 if(!rv&&usk1==1){rv=SDF_GetPrivateKeyAccessRight(s,1,pin,16);api("SDF_GetPrivateKeyAccessRight(USK_SM2[1])",rv);if(!rv){usk_right=1;rv=SDF_InternalSign_ECC(s,1,(SGD_UCHAR*)sm3abc,32,&intSig);api("SDF_InternalSign_ECC",rv);if(!rv){rv=SDF_InternalVerify_ECC(s,1,(SGD_UCHAR*)sm3abc,32,&intSig);api("SDF_InternalVerify_ECC",rv);}rv=SDF_ReleasePrivateKeyAccessRight(s,1);api("SDF_ReleasePrivateKeyAccessRight(USK_SM2[1])",rv);usk_right=0;}}
 /* External key pair and operation smoke. */
 rv=SDF_GenerateKeyPair_ECC(s,SGD_SM2,256,&extPub,&extPriv);api("SDF_GenerateKeyPair_ECC(external)",rv);int ext_ok=(rv==0);
 if(ext_ok){rv=SDF_ExternalSign_ECC(s,SGD_SM2_1,&extPriv,(SGD_UCHAR*)sm3abc,32,&extSig);api("SDF_ExternalSign_ECC",rv);if(!rv){rv=SDF_ExternalVerify_ECC(s,SGD_SM2_1,&extPub,(SGD_UCHAR*)sm3abc,32,&extSig);api("SDF_ExternalVerify_ECC",rv);}}
 /* SM3 multi-call hash against the standard abc vector. */
 rv=SDF_HashInit(s,SGD_SM3,NULL,NULL,0);api("SDF_HashInit",rv);if(!rv){rv=SDF_HashUpdate(s,(SGD_UCHAR*)abc,1);api("SDF_HashUpdate(part1)",rv);rv=SDF_HashUpdate(s,(SGD_UCHAR*)abc+1,2);api("SDF_HashUpdate(part2)",rv);rv=SDF_HashFinal(s,hash,&hl);api("SDF_HashFinal",rv);if(!rv)check("SM3_ABC_KNOWN_VECTOR",hl==32&&memcmp(hash,sm3abc,32)==0);}
 /* Raw session key: SDF_ImportKey, encrypt/decrypt and MAC. */
 for(int i=0;i<16;i++)raw[i]=(SGD_UCHAR)i;for(int i=0;i<32;i++)sample[i]=mac_data1[i]=mac_data2[i]=(SGD_UCHAR)(0x80+i);
 rv=SDF_ImportKey(s,raw,16,&hRaw);api("SDF_ImportKey",rv);if(!rv){SGD_UCHAR c[64],p[64];SGD_UINT32 cl=sizeof(c),pLen=sizeof(p);rv=SDF_Encrypt(s,hRaw,SGD_SM4_ECB,NULL,sample,16,c,&cl);api("SDF_Encrypt(raw-key)",rv);if(!rv){rv=SDF_Decrypt(s,hRaw,SGD_SM4_ECB,NULL,c,cl,p,&pLen);api("SDF_Decrypt(raw-key)",rv);if(!rv)check("SM4_RAW_KEY_ROUNDTRIP",pLen==16&&memcmp(p,sample,16)==0);}rv=SDF_CalculateMAC(s,hRaw,SGD_SM4_MAC,iv1,mac_data1,32,mac1,&ml1);api("SDF_CalculateMAC",rv);if(!rv){ml2=sizeof(mac2);rv=SDF_CalculateMAC(s,hRaw,SGD_SM4_MAC,iv2,mac_data2,32,mac2,&ml2);api("SDF_CalculateMAC(repeat)",rv);if(!rv)check("SM4_MAC_REPEATABLE",ml1==ml2&&ml1==16&&memcmp(mac1,mac2,ml1)==0);}}
 /* KEK slot 2 is pre-existing; generate/import only a temporary session key. */
 {SGD_UCHAR wrapped[512]={0};SGD_UINT32 wrappedLen=sizeof(wrapped);if(kek2==1){rv=SDF_GenerateKeyWithKEK(s,128,SGD_SM4_ECB,2,wrapped,&wrappedLen,&hKEK);api("SDF_GenerateKeyWithKEK(slot2)",rv);if(!rv){rv=SDF_ImportKeyWithKEK(s,SGD_SM4_ECB,2,wrapped,wrappedLen,&hKEKImported);api("SDF_ImportKeyWithKEK(slot2)",rv);if(!rv)compare_handles(s,"KEK_GENERATE_IMPORT_KEY_MATCH",hKEK,hKEKImported);}}else printf("KEK_API_TEST=SKIPPED_no_safe_existing_slot\n");}
 /* File CRUD on one unique, bounded temporary device file. */
 {time_t now=time(NULL);struct tm*tmv=localtime(&now);strftime(test_file,sizeof(test_file),"CT%y%m%d%H%M%S",tmv);SGD_UINT32 fl=0,fc=0;SGD_UCHAR fbuf[4096]={0};rv=enum_files(s,fbuf,&fl,&fc);printf("FILE_PRECHECK RC=0x%08X COUNT=%u\n",rv,fc);if(!rv&&!contains_bytes(fbuf,fl,test_file,(SGD_UINT32)strlen(test_file))){printf("TEST_FILE_NAME=%s\n",test_file);rv=SDF_CreateFile(s,(SGD_UCHAR*)test_file,(SGD_UINT32)strlen(test_file),64);api("SDF_CreateFile",rv);if(!rv){file_created=1;SGD_UCHAR wr[16],rd[32]={0};for(int i=0;i<16;i++)wr[i]=(SGD_UCHAR)(0x40+i);rv=SDF_WriteFile(s,(SGD_UCHAR*)test_file,(SGD_UINT32)strlen(test_file),8,16,wr);api("SDF_WriteFile",rv);SGD_UINT32 rlen=16;rv=SDF_ReadFile(s,(SGD_UCHAR*)test_file,(SGD_UINT32)strlen(test_file),8,&rlen,rd);api("SDF_ReadFile",rv);if(!rv)check("SDF_FILE_OFFSET_DATA_MATCH",rlen==16&&memcmp(wr,rd,16)==0);rv=SDF_DeleteFile(s,(SGD_UCHAR*)test_file,(SGD_UINT32)strlen(test_file));api("SDF_DeleteFile",rv);if(!rv)file_created=0;} }else if(rv){failures++;printf("FILE_PRECHECK=FAIL\n");}else{printf("FILE_NAME_COLLISION=FAIL\n");failures++;}}
 /* Create one UEK key only in a slot confirmed free above; delete it in cleanup. */
 if(uek_idx){rv=SDFE_GenerateKeyPair_ECC(s,256,uek_idx,SDFE_UEK_SM2,pin,16);api("SDFE_GenerateKeyPair_ECC(temp UEK)",rv);if(!rv)created_uek=1;if(created_uek){rv=SDF_ExportEncPublicKey_ECC(s,uek_idx,&encPub);api("SDF_ExportEncPublicKey_ECC",rv);if(!rv)check("ENC_PUBKEY_BITS",encPub.bits==256);
   rv=SDF_GetPrivateKeyAccessRight(s,uek_idx,pin,16);api("SDF_GetPrivateKeyAccessRight(temp UEK)",rv);if(!rv){uek_right=1;
     rv=SDF_GenerateKeyWithIPK_ECC(s,uek_idx,128,(ECCCipher*)&ipkCipher,&hIPK);api("SDF_GenerateKeyWithIPK_ECC",rv);if(!rv){rv=SDF_ImportKeyWithISK_ECC(s,uek_idx,(ECCCipher*)&ipkCipher,&hISK);api("SDF_ImportKeyWithISK_ECC(docx alias SDF_GenerateKeyWithISK_ECC)",rv);if(!rv)compare_handles(s,"IPK_ISK_KEY_MATCH",hIPK,hISK);}
     if(ext_ok){rv=SDF_GenerateKeyWithEPK_ECC(s,128,SGD_SM2_3,&extPub,(ECCCipher*)&epkCipher,&hEPK);api("SDF_GenerateKeyWithEPK_ECC",rv);if(!rv){SGD_UCHAR keybuf[64]={0};SGD_UINT32 kl=sizeof(keybuf);rv=SDF_ExternalDecrypt_ECC(s,SGD_SM2_3,&extPriv,(ECCCipher*)&epkCipher,keybuf,&kl);api("SDF_ExternalDecrypt_EPK_envelope",rv);if(!rv&&kl){rv=SDF_ImportKey(s,keybuf,kl,&hEPKImported);api("SDF_ImportKey(EPK plaintext)",rv);if(!rv)compare_handles(s,"EPK_KEY_MATCH",hEPK,hEPKImported);}memset(keybuf,0,sizeof(keybuf));}}
     if(ext_ok){ECCCipherBuf env_in,env_out;memset(&env_in,0,sizeof(env_in));memset(&env_out,0,sizeof(env_out));static SGD_UCHAR emsg[]="envelope-transfer";rv=SDF_ExternalEncrypt_ECC(s,SGD_SM2_3,&encPub,emsg,sizeof(emsg)-1,(ECCCipher*)&env_in);api("SDF_ExternalEncrypt_ECC(internal UEK public)",rv);if(!rv){rv=SDF_ExchangeDigitEnvelopeBaseOnECC(s,uek_idx,SGD_SM2_3,&extPub,(ECCCipher*)&env_in,(ECCCipher*)&env_out);api("SDF_ExchangeDigitEnvelopeBaseOnECC",rv);if(!rv){SGD_UCHAR dec[128]={0};SGD_UINT32 dl=sizeof(dec);rv=SDF_ExternalDecrypt_ECC(s,SGD_SM2_3,&extPriv,(ECCCipher*)&env_out,dec,&dl);api("SDF_ExternalDecrypt_ECC(transferred)",rv);if(!rv)check("ENVELOPE_TRANSFER_DATA_MATCH",dl==sizeof(emsg)-1&&memcmp(dec,emsg,dl)==0);}}}
     rv=SDF_ReleasePrivateKeyAccessRight(s,uek_idx);api("SDF_ReleasePrivateKeyAccessRight(temp UEK)",rv);uek_right=0;
   }
 }}
 /* Cleanup only resources created by this run. */
 if(file_created){SGD_RV r=SDF_DeleteFile(s,(SGD_UCHAR*)test_file,(SGD_UINT32)strlen(test_file));api("SDF_DeleteFile(cleanup)",r);if(!r)file_created=0;}
 if(usk_right){rv=SDF_ReleasePrivateKeyAccessRight(s,1);api("SDF_ReleasePrivateKeyAccessRight(cleanup USK)",rv);usk_right=0;}
 if(uek_right){rv=SDF_ReleasePrivateKeyAccessRight(s,uek_idx);api("SDF_ReleasePrivateKeyAccessRight(cleanup UEK)",rv);uek_right=0;}
 destroy_key(s,"SDF_DestroyKey(KEK-generated)",&hKEK);destroy_key(s,"SDF_DestroyKey(KEK-imported)",&hKEKImported);destroy_key(s,"SDF_DestroyKey(IPK-generated)",&hIPK);destroy_key(s,"SDF_DestroyKey(ISK-imported)",&hISK);destroy_key(s,"SDF_DestroyKey(EPK-generated)",&hEPK);destroy_key(s,"SDF_DestroyKey(EPK-imported)",&hEPKImported);destroy_key(s,"SDF_DestroyKey(raw-imported)",&hRaw);
 if(created_uek){if(!uek_right){rv=SDF_GetPrivateKeyAccessRight(s,uek_idx,pin,16);api("SDF_GetPrivateKeyAccessRight(cleanup UEK)",rv);if(!rv)uek_right=1;}if(uek_right){rv=SDFE_DelUserKey(s,0,uek_idx,SDFE_UEK_SM2);api("SDFE_DelUserKey(temp UEK cleanup)",rv);if(!rv)created_uek=0;}}
 if(uek_idx){rv=SDFE_GetAsymKeySlotStatus(s,SDFE_UEK_SM2,uek_idx,&uek_post);printf("POST_UEK_SM2[%u]=%u RC=0x%08X\n",uek_idx,uek_post,rv);if(rv||uek_post!=0){printf("UEK_CLEANUP_STATE=FAIL\n");failures++;}else printf("UEK_CLEANUP_STATE=PASS\n");}
 rv=SDFE_GetAsymKeySlotStatus(s,SDFE_USK_SM2,1,&usk1_post);printf("POST_USK_SM2[1]=%u RC=0x%08X\n",usk1_post,rv);if(rv||usk1_post!=usk1){printf("USK_PRESERVED=FAIL\n");failures++;}else printf("USK_PRESERVED=PASS\n");
 {SGD_UINT32 kl=4096,st=0;rv=SDFE_GetKEKSlotStatus(s,2,&st);printf("POST_KEK[2]=%u RC=0x%08X\n",st,rv);if(rv||st!=kek2){printf("KEK_PRESERVED=FAIL\n");failures++;}else printf("KEK_PRESERVED=PASS\n");SGD_UCHAR fb[4096]={0};rv=SDFE_EnumFile(s,fb,&kl,&files_after);printf("POST_FILE_COUNT=%u RC=0x%08X\n",files_after,rv);if(rv||files_after!=files_before){printf("FILE_STATE_RESTORED=FAIL\n");failures++;}else printf("FILE_STATE_RESTORED=PASS\n");}
 rv=SDF_CloseSession(s);api("SDF_CloseSession",rv);rv=SDF_CloseDevice(dev);api("SDF_CloseDevice",rv);
 memset(pin,0,sizeof(pin));printf("API_SUITE_FAILURES=%d\n",failures);return failures?1:0;
}
