#include <libdjvu/miniexp.h>
#include <libdjvu/ddjvuapi.h>

/* Function-like macros in ddjvuapi.h are invisible to Swift; wrap them. */
static inline void djr_document_release(ddjvu_document_t *d) { ddjvu_document_release(d); }
static inline void djr_page_release(ddjvu_page_t *p) { ddjvu_page_release(p); }
static inline ddjvu_status_t djr_document_status(ddjvu_document_t *d) { return ddjvu_document_decoding_status(d); }
static inline ddjvu_status_t djr_page_status(ddjvu_page_t *p) { return ddjvu_page_decoding_status(p); }
