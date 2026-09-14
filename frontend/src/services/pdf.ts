import toast from "react-hot-toast";

/**
 * Open a PDF that requires an Authorization header.
 * A plain <a href> can't carry the JWT, so fetch the bytes then open a blob URL.
 * Reports failures to the user instead of rejecting silently.
 */
export async function openPdf(url: string, token: string | null): Promise<void> {
  try {
    const res = await fetch(url, { headers: token ? { Authorization: `Bearer ${token}` } : {} });
    if (!res.ok) throw new Error(`PDF request failed (${res.status})`);
    const blobUrl = URL.createObjectURL(await res.blob());
    const win = window.open(blobUrl, "_blank");
    if (!win) toast("Allow pop-ups to view the PDF, or check your downloads.");
    setTimeout(() => URL.revokeObjectURL(blobUrl), 60_000);
  } catch {
    toast.error("Could not open the PDF. Please try again.");
  }
}
