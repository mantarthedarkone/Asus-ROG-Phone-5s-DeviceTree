/*
 * dms_set_online — force modem DMS operating mode via QMI.
 *
 * Used to leave FACTORY_TEST_MODE (ril.ftm.mode=1) so RADIO_POWER can
 * succeed. Links QMI by dlopen of vendor libqmi_cci / libqmiservices
 * (same pattern as hardware/qcom-caf/wlan/wcnss-service).
 *
 * Usage:
 *   dms_set_online           # GET then SET ONLINE then GET
 *   dms_set_online get       # GET only
 *   dms_set_online online    # SET ONLINE (0)
 *   dms_set_online offline   # SET OFFLINE (3)
 *   dms_set_online lowpower  # SET LOW_POWER (1)
 */

#define LOG_TAG "dms_set_online"
#include <log/log.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <dlfcn.h>
#include <unistd.h>

#define QMI_NO_ERR 0
#define QMI_CLIENT_INSTANCE_ANY 0xffff
#define QMI_DMS_GET_DEVICE_SERIAL_NUMBERS_REQ_V01 0x0025
#define QMI_DMS_GET_DEVICE_MFR_REQ_V01 0x0021
#define QMI_DMS_GET_DEVICE_MODEL_ID_REQ_V01 0x0022
#define QMI_DMS_GET_DEVICE_REV_ID_REQ_V01 0x0023
#define QMI_DMS_GET_MSISDN_REQ_V01 0x0024
#define QMI_DMS_GET_OPERATING_MODE_REQ_V01 0x002D
#define QMI_DMS_SET_OPERATING_MODE_REQ_V01 0x002E
#define QMI_DMS_GET_DEVICE_HARDWARE_REV_REQ_V01 0x002C
#define DMS_TIMEOUT_MS 5000

enum {
    OP_ONLINE = 0x00,
    OP_LOW_POWER = 0x01,
    OP_FACTORY = 0x02,
    OP_OFFLINE = 0x03,
};

typedef int qmi_client_error_type;
typedef void *qmi_client_type;
/* Real qmi_client_os_params is larger; zeroed buffer is enough for QRTR path. */
typedef struct {
    char opaque[512];
} qmi_client_os_params;
typedef void *qmi_idl_service_object_type;

static void *libqmi_cci;
static void *libqmiservices;
static qmi_client_type client;

static int (*qmi_client_init_instance)(
        qmi_idl_service_object_type, unsigned int, void *, void *,
        void *, uint32_t, qmi_client_type *);
static int (*qmi_client_send_msg_sync)(
        qmi_client_type, unsigned int, void *, unsigned int,
        void *, unsigned int, unsigned int);
static int (*qmi_client_release)(qmi_client_type);
static void *(*dms_get_service_object_internal_v01)(int32_t, int32_t, int32_t);

static const char *mode_name(int m) {
    switch (m) {
        case OP_ONLINE: return "ONLINE";
        case OP_LOW_POWER: return "LOW_POWER";
        case OP_FACTORY: return "FACTORY_TEST_MODE";
        case OP_OFFLINE: return "OFFLINE";
        case 4: return "RESETTING";
        case 5: return "SHUTTING_DOWN";
        case 6: return "PERSISTENT_LOW_POWER";
        case 7: return "MODE_ONLY_LOW_POWER";
        default: return "UNKNOWN";
    }
}

static void *dlopen_vendor(const char *name) {
    char path[128];
    void *h;
    snprintf(path, sizeof(path), "/vendor/lib64/%s", name);
    h = dlopen(path, RTLD_NOW);
    if (h)
        return h;
    h = dlopen(name, RTLD_NOW);
    if (h)
        return h;
    fprintf(stderr, "dlopen %s: %s\n", name, dlerror());
    return NULL;
}

static int load_qmi(void) {
    libqmi_cci = dlopen_vendor("libqmi_cci.so");
    if (!libqmi_cci)
        return -1;
    libqmiservices = dlopen_vendor("libqmiservices.so");
    if (!libqmiservices)
        return -1;

    qmi_client_init_instance = dlsym(libqmi_cci, "qmi_client_init_instance");
    qmi_client_send_msg_sync = dlsym(libqmi_cci, "qmi_client_send_msg_sync");
    qmi_client_release = dlsym(libqmi_cci, "qmi_client_release");
    dms_get_service_object_internal_v01 =
            dlsym(libqmiservices, "dms_get_service_object_internal_v01");

    printf("syms: init=%p send=%p release=%p dms_get=%p\n",
           (void *)qmi_client_init_instance,
           (void *)qmi_client_send_msg_sync,
           (void *)qmi_client_release,
           (void *)dms_get_service_object_internal_v01);

    if (!qmi_client_init_instance || !qmi_client_send_msg_sync ||
        !qmi_client_release || !dms_get_service_object_internal_v01) {
        fprintf(stderr, "missing QMI symbols\n");
        return -1;
    }
    return 0;
}

static qmi_idl_service_object_type find_dms_object(void) {
    /* The decoded layouts below are specific to the captured ASUS 1/0x53/6 ABI.
     * Do not probe arbitrary versions and interpret them with this layout. */
    void *obj = dms_get_service_object_internal_v01(1, 0x53, 6);
    if (!obj)
        fprintf(stderr, "Unsupported DMS IDL ABI (expected 1/0x53/6)\n");
    return obj;
}

static int connect_dms(void) {
    qmi_idl_service_object_type svc = find_dms_object();
    if (!svc) {
        fprintf(stderr, "dms_get_service_object failed\n");
        return -1;
    }
    qmi_client_os_params os_params;
    memset(&os_params, 0, sizeof(os_params));
    setlinebuf(stdout);
    int rc = qmi_client_init_instance(
            svc, QMI_CLIENT_INSTANCE_ANY, NULL, NULL,
            &os_params, 10000, &client);
    if (rc != QMI_NO_ERR) {
        fprintf(stderr, "qmi_client_init_instance failed: %d\n", rc);
        return -1;
    }
    return 0;
}

static void hex_dump(const char *tag, const void *p, size_t n) {
    const unsigned char *b = p;
    printf("%s (%zu):", tag, n);
    for (size_t i = 0; i < n && i < 48; i++)
        printf(" %02x", b[i]);
    printf("\n");
}

/*
 * ASUS libqmiservices (IDL minor 0x53) decodes GET into a C layout where
 * operating_mode appears at offset 8 (after an 8-byte resp/result block),
 * not at offset 0 like older public headers.
 */
static int response_ok(const unsigned char *buf, const char *operation) {
    int32_t result, error;
    memcpy(&result, buf, sizeof(result));
    memcpy(&error, buf + 4, sizeof(error));
    if (result != 0 || error != 0) {
        fprintf(stderr, "%s rejected: result=%d error=0x%x\n",
                operation, result, (unsigned)error);
        return -1;
    }
    return 0;
}

static int decode_mode(const unsigned char *buf) {
    int32_t mode;
    memcpy(&mode, buf + 8, sizeof(mode));
    return mode >= 0 && mode <= 8 ? mode : -1;
}

static int get_mode(int *out_mode) {
    if (out_mode)
        *out_mode = -1;
    unsigned char resp_buf[256];
    memset(resp_buf, 0, sizeof(resp_buf));

    int rc = qmi_client_send_msg_sync(
            client, QMI_DMS_GET_OPERATING_MODE_REQ_V01,
            NULL, 0, resp_buf, sizeof(resp_buf), DMS_TIMEOUT_MS);
    if (rc != QMI_NO_ERR) {
        fprintf(stderr, "GET_OPERATING_MODE transport err %d\n", rc);
        return -1;
    }
    hex_dump("GET raw", resp_buf, 32);
    if (response_ok(resp_buf, "GET_OPERATING_MODE") != 0)
        return -1;
    int mode = decode_mode(resp_buf);
    if (mode < 0) {
        fprintf(stderr, "GET_OPERATING_MODE returned an unknown mode\n");
        return -1;
    }
    printf("GET_OPERATING_MODE: mode=%d (%s)\n", mode, mode_name(mode));
    if (out_mode)
        *out_mode = mode;
    return 0;
}

static int set_mode(int mode) {
    /* Captured ASUS IDL 1/0x53/6 request size. Optional fields stay unset. */
    unsigned char req_buf[16] = {0};
    unsigned char resp_buf[128] = {0};
    int32_t m = mode;
    memcpy(req_buf, &m, sizeof(m));

    printf("SET_OPERATING_MODE -> %d (%s)\n", mode, mode_name(mode));
    int rc = qmi_client_send_msg_sync(
            client, QMI_DMS_SET_OPERATING_MODE_REQ_V01,
            req_buf, sizeof(req_buf), resp_buf, sizeof(resp_buf), DMS_TIMEOUT_MS);
    if (rc != QMI_NO_ERR) {
        fprintf(stderr, "SET_OPERATING_MODE transport err %d\n", rc);
        return -1;
    }
    hex_dump("SET raw", resp_buf, 16);
    return response_ok(resp_buf, "SET_OPERATING_MODE");
}

/* Print any printable C-strings found in a QMI decode buffer (IMEI etc.). */
static void print_printable_runs(const unsigned char *buf, size_t n) {
    size_t i = 0;
    int any = 0;
    while (i < n) {
        while (i < n && (buf[i] < 0x20 || buf[i] > 0x7e))
            i++;
        size_t start = i;
        while (i < n && buf[i] >= 0x20 && buf[i] <= 0x7e)
            i++;
        size_t len = i - start;
        /* IMEI is 14–16 digits; MEID/ESN shorter; model strings longer */
        if (len >= 8 && len <= 64) {
            printf("  string@%zu: \"%.*s\"\n", start, (int)len, buf + start);
            any = 1;
        }
    }
    if (!any)
        printf("  (no printable strings len 8..64 in response)\n");
}

/*
 * Read-only: QMI DMS identity (modem-side IMEI/ESN/MEID path).
 * Does NOT write NV. Use to separate "Android masks IMEI while OFFLINE"
 * from "modem EFS identity is empty".
 */
static int get_ids(void) {
    struct {
        unsigned msg_id;
        const char *name;
    } msgs[] = {
            {QMI_DMS_GET_DEVICE_SERIAL_NUMBERS_REQ_V01, "GET_DEVICE_SERIAL_NUMBERS"},
            {QMI_DMS_GET_DEVICE_MFR_REQ_V01, "GET_DEVICE_MFR"},
            {QMI_DMS_GET_DEVICE_MODEL_ID_REQ_V01, "GET_DEVICE_MODEL_ID"},
            {QMI_DMS_GET_DEVICE_REV_ID_REQ_V01, "GET_DEVICE_REV_ID"},
            {QMI_DMS_GET_MSISDN_REQ_V01, "GET_MSISDN"},
            {QMI_DMS_GET_DEVICE_HARDWARE_REV_REQ_V01, "GET_DEVICE_HARDWARE_REV"},
    };
    unsigned char resp[512];
    int saw_imei_digits = 0;

    for (size_t i = 0; i < sizeof(msgs) / sizeof(msgs[0]); i++) {
        memset(resp, 0, sizeof(resp));
        int rc = qmi_client_send_msg_sync(
                client, msgs[i].msg_id, NULL, 0, resp, sizeof(resp),
                DMS_TIMEOUT_MS);
        printf("\n== %s (0x%04x) rc=%d ==\n", msgs[i].name, msgs[i].msg_id, rc);
        if (rc != QMI_NO_ERR) {
            fprintf(stderr, "  transport err %d\n", rc);
            continue;
        }
        /* result/error often first 8 bytes of decoded C struct */
        int32_t result = 0, error = 0;
        memcpy(&result, resp + 0, 4);
        memcpy(&error, resp + 4, 4);
        printf("  fields[0]=%d fields[4]=%d (often result/error)\n", result, error);
        hex_dump("  raw", resp, 64);
        print_printable_runs(resp, sizeof(resp));

        /* crude: look for 14–16 consecutive ASCII digits */
        for (size_t j = 0; j + 14 < sizeof(resp); j++) {
            size_t k = 0;
            while (j + k < sizeof(resp) && resp[j + k] >= '0' &&
                   resp[j + k] <= '9' && k < 16)
                k++;
            if (k >= 14) {
                printf("  DIGITS@%zu: %.*s\n", j, (int)k, resp + j);
                saw_imei_digits = 1;
            }
        }
    }

    printf("\n== summary ==\n");
    if (saw_imei_digits)
        printf("Modem DMS returned digit strings that look like IMEI/MEID.\n");
    else
        printf("Modem DMS did NOT return IMEI-like digit strings "
               "(identity empty, denied, or layout still opaque).\n");
    printf("Compare with ASUS factory file:\n");
    printf("  cat /mnt/vendor/persist/IMEI\n");
    return saw_imei_digits ? 0 : 1;
}

static void usage(const char *argv0) {
    fprintf(stderr,
            "Usage: %s [get|online|offline|lowpower|factory|ids|imei]\n"
            "  get/online/...  operating mode (may SET mode)\n"
            "  ids|imei        read-only DMS serial/IMEI dump (no NV write)\n"
            "  default: get, set online, get again\n",
            argv0);
}

int main(int argc, char **argv) {
    const char *cmd = "default";
    if (argc >= 2)
        cmd = argv[1];

    if (!strcmp(cmd, "-h") || !strcmp(cmd, "--help")) {
        usage(argv[0]);
        return 0;
    }

    if (load_qmi() != 0)
        return 1;
    if (connect_dms() != 0)
        return 1;

    int mode = -1;
    int rc = 0;

    if (!strcmp(cmd, "ids") || !strcmp(cmd, "imei") || !strcmp(cmd, "serial")) {
        get_mode(&mode); /* context only */
        rc = get_ids();
    } else if (!strcmp(cmd, "get")) {
        rc = get_mode(&mode);
    } else if (!strcmp(cmd, "online") || !strcmp(cmd, "default")) {
        if (get_mode(&mode) != 0) {
            rc = -1;
            goto done;
        }
        /*
         * Direct FTM→ONLINE is rejected with QMI_ERR_INVALID_TRANSITION (0x34).
         * Go FTM → OFFLINE → ONLINE (sometimes LOW_POWER works as intermediate).
         */
        if (mode == OP_FACTORY) {
            printf("Leaving FTM via OFFLINE intermediate...\n");
            rc = set_mode(OP_OFFLINE);
            sleep(2);
            if (get_mode(&mode) != 0 || rc != 0 || mode != OP_OFFLINE) {
                rc = -1;
                goto done;
            }
        }
        if (mode != OP_ONLINE) {
            rc = set_mode(OP_ONLINE);
            sleep(2);
            get_mode(&mode);
        }
        if (mode >= 0 && mode != OP_ONLINE && mode != OP_FACTORY) {
            printf("Retry ONLINE after LOW_POWER...\n");
            set_mode(OP_LOW_POWER);
            sleep(1);
            rc = set_mode(OP_ONLINE);
            sleep(2);
            get_mode(&mode);
        }
        rc = (mode == OP_ONLINE) ? 0 : -1;
        if (mode == OP_ONLINE)
            printf("OK: modem is ONLINE — restart qcril / toggle airplane\n");
        else
            printf("WARN: modem still %s (%d) after transition attempts\n",
                   mode_name(mode), mode);
    } else if (!strcmp(cmd, "offline")) {
        rc = set_mode(OP_OFFLINE);
        if (get_mode(&mode) != 0 || mode != OP_OFFLINE)
            rc = -1;
    } else if (!strcmp(cmd, "lowpower")) {
        rc = set_mode(OP_LOW_POWER);
        if (get_mode(&mode) != 0 || mode != OP_LOW_POWER)
            rc = -1;
    } else if (!strcmp(cmd, "factory")) {
        rc = set_mode(OP_FACTORY);
        if (get_mode(&mode) != 0 || mode != OP_FACTORY)
            rc = -1;
    } else if (!strcmp(cmd, "reset") || !strcmp(cmd, "resetting")) {
        /* DMS_OP_MODE_RESETTING = 4 — modem reboot, often comes back ONLINE */
        get_mode(&mode);
        rc = set_mode(4);
        printf("Waiting for modem after RESETTING...\n");
        for (int i = 0; i < 15; i++) {
            sleep(2);
            if (get_mode(&mode) == 0 && mode != 4)
                break;
        }
        if (mode != OP_ONLINE) {
            set_mode(OP_ONLINE);
            sleep(2);
            get_mode(&mode);
        }
        rc = (mode == OP_ONLINE) ? 0 : -1;
        printf("After reset: %s (%d)\n", mode_name(mode), mode);
    } else {
        usage(argv[0]);
        rc = 1;
    }

done:
    if (client)
        qmi_client_release(client);
    return rc == 0 ? 0 : 2;
}
