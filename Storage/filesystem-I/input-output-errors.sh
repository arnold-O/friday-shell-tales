### FILESYSTEM INPUT and OUTPUT ERRORS

It’s been about 4 months since I posted here, so I figured I’d come back with a real Linux troubleshooting story.

🔧 **RHEL Emergency Mode: Recovering a Full `/var/log` When the LVM Device Node Was Missing**

A server had reached **100% usage on `/var/log`**, which started affecting normal server operations.

The server was taken into emergency mode so I could investigate without the usual services continuously writing to the filesystem.

The interesting part?

The LVM logical volume was **not missing**.

I checked:

```bash
lvs
```

The `var_log` LV was there.

Then:

```bash
vgchange -ay
dmsetup ls
```

LVM was aware of the LV, and device-mapper had it active.

But:

```bash
ls -l /dev/mapper/
```

did **not** show:

```text
/dev/mapper/rhel-var_log
```

That was the clue.

I checked the device-mapper information:

```bash
dmsetup info rhel-var_log
```

and found the device associated with:

```text
Major: 253
Minor: 9
```

The underlying device existed:

```text
/dev/dm-9
```

I was then able to mount the XFS filesystem directly:

```bash
mount -t xfs /dev/dm-9 /var/log
```

That confirmed something important:

**The LV and filesystem were healthy enough to mount. The problem was the missing device-mapper node, not a missing LV or an XFS filesystem that needed repair.**

I then identified what was consuming the filesystem:

```bash
du -xhd1 /var/log | sort -h
```

and:

```bash
find /var/log -xdev -type f -printf '%s %p\n' | sort -n | tail -20
```

After identifying the appropriate large log file, I recovered space safely by truncating it rather than deleting it:

```bash
truncate -s 0 /var/log/<large-log-file>
```

Then came the key step:

```bash
dmsetup mknodes
```

This recreated the missing device-mapper nodes.

After that:

```bash
ls -l /dev/mapper/
```

showed the expected:

```text
/dev/mapper/rhel-var_log -> ../dm-9
```

I could then mount the filesystem using its normal configured path seen below:

```bash
mount /dev/mapper/rhel-var_log /var/log
```

and verify everything with:

```bash
findmnt /var/log
df -hT /var/log
```

### The troubleshooting lesson

This was a good reminder that Linux storage troubleshooting is layered.

Don't immediately assume:

> "The device isn't in `/dev/mapper`, so the LV is gone."

Instead, work down the stack:

```text
LVM
 ↓
VG/LV activation
 ↓
device-mapper
 ↓
/dev/dm-*
 ↓
/dev/mapper/*
 ↓
filesystem
 ↓
mount point
```

In this case:

```
LVM LV 
device-mapper 
/dev/dm-9 
/dev/mapper node 
XFS filesystem 
/var/log mount 
```

The fix was therefore not `mkfs`, `lvremove`, or `xfs_repair`.

It was:

```bash
dmsetup mknodes
```


Bye from oshos...