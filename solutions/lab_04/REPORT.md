# Отчёт по практической работе №4
## Подсистема хранения Linux: диски, файловые системы, LVM

---

## Цель работы

Освоить работу с блочными устройствами, разделами, файловыми системами и логическими томами LVM. Настроить автомонтирование, восстановить зеркало после отказа диска и создать снапшот во время записи. Доработать скрипт инвентаризации.

## Часть 1. Подключение диска и монтирование файловой системы

Подключил к ВМ диск на 2 ГиБ. Для следующих частей сразу добавил ещё семь дисков d1–d7. По серийному номеру lab4d0 определил новый диск `/dev/vda`. Корень системы расположен на `/dev/vdg1`.

```text
# lsblk -o NAME,SERIAL,SIZE,TYPE,MOUNTPOINTS
NAME    SERIAL   SIZE TYPE MOUNTPOINTS
sr0     QM00003  370K rom
vda     lab4d0     2G disk
vdb     lab4d1     2G disk
vdc     lab4d2     2G disk
vdd     lab4d3     2G disk
vde     lab4d4     2G disk
vdf     lab4d5     2G disk
vdg               12G disk
|-vdg1          11.9G part /
|-vdg14            3M part
`-vdg15          124M part /boot/efi
vdh     lab4d6     2G disk
vdi     lab4d7     2G disk
# blockdev --getss --getsz /dev/vda
512
4194304
```

Вывод `blockdev --getss --getsz /dev/vda` дал 512 и 4194304. Получилось 512 × 4194304 = 2147483648 байт. В `fdisk /dev/vda` создал таблицу GPT командой g, затем командой n создал раздел с размером +1G. Сохранил изменения через w.

```text
# fdisk -l /dev/vda
Disk /dev/vda: 2 GiB, 2147483648 bytes, 4194304 sectors
Units: sectors of 1 * 512 = 512 bytes
Sector size (logical/physical): 512 bytes / 512 bytes
I/O size (minimum/optimal): 512 bytes / 512 bytes
Disklabel type: gpt
Disk identifier: 8E85027F-2E8E-485E-98BE-5642C268DA60

Device     Start     End Sectors Size Type
/dev/vda1   2048 2099199 2097152   1G Linux filesystem
# lsblk /dev/vda
NAME   MAJ:MIN RM SIZE RO TYPE MOUNTPOINTS
vda    254:0    0   2G  0 disk
`-vda1 254:1    0   1G  0 part
```

Создал ext4 и определил UUID файловой системы.

```text
# mkfs.ext4 /dev/vda1
Creating filesystem with 262144 4k blocks and 65536 inodes
# blkid /dev/vda1
/dev/vda1: UUID="767ebe37-efed-42e4-877e-ef60db3b6140" BLOCK_SIZE="4096" TYPE="ext4" PARTUUID="6be067a6-11ba-466e-a75e-c629d6be14f9"
```

Вывод команды `df -h` до монтирования

```text
# df -h
Filesystem      Size  Used Avail Use% Mounted on
udev            1.3G     0  1.3G   0% /dev
tmpfs           252M  576K  251M   1% /run
/dev/vdg1        12G  3.7G  7.4G  34% /
tmpfs           1.3G     0  1.3G   0% /dev/shm
tmpfs           5.0M     0  5.0M   0% /run/lock
tmpfs           1.3G     0  1.3G   0% /tmp
tmpfs           1.0M     0  1.0M   0% /run/credentials/systemd-journald.service
tmpfs           1.0M     0  1.0M   0% /run/credentials/systemd-resolved.service
/dev/vdg15      124M  8.9M  115M   8% /boot/efi
tmpfs           1.0M     0  1.0M   0% /run/credentials/systemd-networkd.service
tmpfs           1.0M     0  1.0M   0% /run/credentials/getty@tty1.service
tmpfs           1.0M     0  1.0M   0% /run/credentials/serial-getty@ttyS0.service
tmpfs           252M  4.0K  252M   1% /run/user/1000
```

Смонтировал `/dev/vda1` в `/mnt/disk1`. Скопировал файл lol.txt и проверил его содержимое. Вывод после монтирования

```text
# mkdir -p /mnt/disk1
# mount /dev/vda1 /mnt/disk1
# echo 'Linux lab 4' >lol.txt
# cp lol.txt /mnt/disk1/
# cat /mnt/disk1/lol.txt
Linux lab 4
# df -h
Filesystem      Size  Used Avail Use% Mounted on
udev            1.3G     0  1.3G   0% /dev
tmpfs           252M  576K  251M   1% /run
/dev/vdg1        12G  3.7G  7.4G  34% /
tmpfs           1.3G     0  1.3G   0% /dev/shm
tmpfs           5.0M     0  5.0M   0% /run/lock
tmpfs           1.3G     0  1.3G   0% /tmp
tmpfs           1.0M     0  1.0M   0% /run/credentials/systemd-journald.service
tmpfs           1.0M     0  1.0M   0% /run/credentials/systemd-resolved.service
/dev/vdg15      124M  8.9M  115M   8% /boot/efi
tmpfs           1.0M     0  1.0M   0% /run/credentials/systemd-networkd.service
tmpfs           1.0M     0  1.0M   0% /run/credentials/getty@tty1.service
tmpfs           1.0M     0  1.0M   0% /run/credentials/serial-getty@ttyS0.service
tmpfs           252M  4.0K  252M   1% /run/user/1000
/dev/vda1       974M  284K  906M   1% /mnt/disk1
```

## Часть 2. Получение информации и изменение параметров файловой системы

Определил устройство корневой ФС командой `findmnt -no SOURCE /`. Для него вывел сведения из суперблока, количество inode и доступное место.

```text
# findmnt -no SOURCE /
/dev/vdg1
# tune2fs -l /dev/vdg1
Filesystem magic number:  0xEF53
Filesystem state:         clean
Inode count:              778240
Block count:              3112955
Reserved block count:     132039
Free blocks:              2077853
Free inodes:              687848
Block size:               4096
Last write time:          Thu Dec 24 04:08:47 2026
Mount count:              3
Reserved blocks uid:      0 (user root)
Reserved blocks gid:      0 (group root)
# df -hi /
Filesystem     Inodes IUsed IFree IUse% Mounted on
/dev/vdg1        760K   89K  672K   12% /
# df -i /
Filesystem     Inodes IUsed  IFree IUse% Mounted on
/dev/vdg1      778240 90539 687701   12% /
# df -h /
Filesystem      Size  Used Avail Use% Mounted on
/dev/vdg1        12G  3.7G  7.4G  34% /
```

Для нового раздела отдельно проверил количество зарезервированных блоков до и после изменения резерва.

```text
# tune2fs -l /dev/vda1 | grep -E "Block count|Reserved block count|Block size"
Block count:              262144
Reserved block count:     13107
Block size:               4096
# tune2fs -m 1 /dev/vda1
tune2fs 1.47.2 (1-Jan-2025)
Setting reserved blocks percentage to 1% (2621 blocks)
# tune2fs -l /dev/vda1 | grep -E "Block count|Reserved block count"
Block count:              262144
Reserved block count:     2621
```

Было 13107 / 262144 × 100 ≈ 5 %, стало 2621 / 262144 × 100 ≈ 1 %. Количество блоков ФС осталось прежним. Для обычных пользователей освободилось около 40 МиБ.

## Часть 3. Изменение размера раздела и файловой системы

Сначала вывел размер смонтированной ФС, затем размонтировал её и посмотрел границы раздела.

```text
# df -h /mnt/disk1
Filesystem      Size  Used Avail Use% Mounted on
/dev/vda1       974M  284K  947M   1% /mnt/disk1
# umount /mnt/disk1
# fdisk -l /dev/vda
Disk /dev/vda: 2 GiB, 2147483648 bytes, 4194304 sectors
Units: sectors of 1 * 512 = 512 bytes
Sector size (logical/physical): 512 bytes / 512 bytes
I/O size (minimum/optimal): 512 bytes / 512 bytes
Disklabel type: gpt
Disk identifier: 8E85027F-2E8E-485E-98BE-5642C268DA60

Device     Start     End Sectors Size Type
/dev/vda1   2048 2099199 2097152   1G Linux filesystem
```

В fdisk удалил запись о разделе и создал заново с начальным сектором 2048. Конечный сектор выбрал по умолчанию. С помощью `--wipe-partitions never` сохранил сигнатуру ext4.

```text
# fdisk --wipe-partitions never /dev/vda
# udevadm settle
# fdisk -l /dev/vda
Disk /dev/vda: 2 GiB, 2147483648 bytes, 4194304 sectors
Units: sectors of 1 * 512 = 512 bytes
Sector size (logical/physical): 512 bytes / 512 bytes
I/O size (minimum/optimal): 512 bytes / 512 bytes
Disklabel type: gpt
Disk identifier: 8E85027F-2E8E-485E-98BE-5642C268DA60

Device     Start     End Sectors Size Type
/dev/vda1   2048 4192255 4190208   2G Linux filesystem
```

После изменения таблицы раздел стал больше, но ext4 по-прежнему занимала 262144 блока. Проверил ФС и увеличил её командой resize2fs.

```text
# e2fsck -f -p /dev/vda1
/dev/vda1: 13/65536 files (0.0% non-contiguous), 13020/262144 blocks
# tune2fs -l /dev/vda1 | grep -E 'Block size|Block count'
Block count:              262144
Block size:               4096
# resize2fs /dev/vda1
resize2fs 1.47.2 (1-Jan-2025)
Resizing the filesystem on /dev/vda1 to 523776 (4k) blocks.
The filesystem on /dev/vda1 is now 523776 (4k) blocks long.

# mount /dev/vda1 /mnt/disk1
# df -h /mnt/disk1
Filesystem      Size  Used Avail Use% Mounted on
/dev/vda1       2.0G  284K  1.9G   1% /mnt/disk1
# cmp lol.txt /mnt/disk1/lol.txt
# sha256sum lol.txt /mnt/disk1/lol.txt
3b87b231fed83df6f7884349e4df588e242223da26208f17beb1938979bd01e2  lol.txt
3b87b231fed83df6f7884349e4df588e242223da26208f17beb1938979bd01e2  /mnt/disk1/lol.txt
```

После увеличения ФС содержит 523776 блоков по 4096 байт. Команда cmp завершилась без вывода, контрольные суммы файла совпали.

## Часть 4. Логические тома LVM

Установил пакет lvm2. На каждом из семи дисков создал раздел на всё доступное место. При первом запуске fdisk оставил тип Linux filesystem после ввода LVM. Установил тип Linux LVM по GUID через sfdisk.

```text
# sfdisk --part-type /dev/vdb 1 E6D6D379-F507-44C2-A23C-238F2A3DF928
└─vdb1                              Linux LVM
└─vdc1                              Linux LVM
└─vdd1                              Linux LVM
└─vde1                              Linux LVM
└─vdf1                              Linux LVM
└─vdh1                              Linux LVM
└─vdi1                              Linux LVM
```

Создал физические тома и проверил их командой pvs.

```text
# pvcreate /dev/vdb1
# pvcreate /dev/vdc1
# pvcreate /dev/vdd1
# pvcreate /dev/vde1
# pvcreate /dev/vdf1
# pvcreate /dev/vdh1
# pvcreate /dev/vdi1
# pvs
  PV         VG Fmt  Attr PSize  PFree
  /dev/vdb1     lvm2 ---  <2.00g <2.00g
  /dev/vdc1     lvm2 ---  <2.00g <2.00g
  /dev/vdd1     lvm2 ---  <2.00g <2.00g
  /dev/vde1     lvm2 ---  <2.00g <2.00g
  /dev/vdf1     lvm2 ---  <2.00g <2.00g
  /dev/vdh1     lvm2 ---  <2.00g <2.00g
  /dev/vdi1     lvm2 ---  <2.00g <2.00g
```

Для gr01 создал линейный том на 3 ГиБ, для gr02 — чередующийся с двумя полосами по 64 КиБ на всё свободное место, для gr03 — зеркало на 1 ГиБ. Дождался синхронизации, создал файловые системы ext4 и смонтировал их.

```text
# vgcreate gr01 /dev/vdb1 /dev/vdc1
# lvcreate -L 3G -n lv_linear gr01
# vgcreate gr02 /dev/vdd1 /dev/vde1
# lvcreate -l 100%FREE -i 2 -I 64 -n lv_stripe gr02
# vgcreate gr03 /dev/vdf1 /dev/vdh1
# lvcreate --type raid1 -m 1 -L 1G -n lv_mirror gr03
  lv_mirror            100.00   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
# mkfs.ext4 /dev/gr01/lv_linear
# mount /dev/gr01/lv_linear /mnt/vol1
# mkfs.ext4 /dev/gr02/lv_stripe
# mount /dev/gr02/lv_stripe /mnt/vol2
# mkfs.ext4 /dev/gr03/lv_mirror
# mount /dev/gr03/lv_mirror /mnt/vol3
```

Фрагменты вывода vgdisplay и lvdisplay. Размер физического экстента во всех группах 4 МиБ.

```text
# vgdisplay
  VG Name               gr02
  PE Size               4.00 MiB
  Total PE              1022
  Free  PE / Size       0 / 0
  VG Name               gr01
  PE Size               4.00 MiB
  Total PE              1022
  Free  PE / Size       254 / 1016.00 MiB
  VG Name               gr03
  PE Size               4.00 MiB
  Total PE              1022
  Free  PE / Size       508 / 1.98 GiB
# lvdisplay
  LV Path                /dev/gr02/lv_stripe
  VG Name                gr02
  LV Size                3.99 GiB
  Current LE             1022
  LV Path                /dev/gr01/lv_linear
  VG Name                gr01
  LV Size                3.00 GiB
  Current LE             768
  LV Path                /dev/gr03/lv_mirror
  VG Name                gr03
  LV Size                1.00 GiB
  Current LE             256
```

Вывод lsblk, vgs, lvs и df перед расширением

```text
# lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS
NAME                         SIZE TYPE MOUNTPOINTS
sr0                          370K rom
vda                            2G disk
`-vda1                         2G part /mnt/disk1
vdb                            2G disk
`-vdb1                         2G part
  `-gr01-lv_linear             3G lvm  /mnt/vol1
vdc                            2G disk
`-vdc1                         2G part
  `-gr01-lv_linear             3G lvm  /mnt/vol1
vdd                            2G disk
`-vdd1                         2G part
  `-gr02-lv_stripe             4G lvm  /mnt/vol2
vde                            2G disk
`-vde1                         2G part
  `-gr02-lv_stripe             4G lvm  /mnt/vol2
vdf                            2G disk
`-vdf1                         2G part
  |-gr03-lv_mirror_rmeta_0     4M lvm
  | `-gr03-lv_mirror           1G lvm  /mnt/vol3
  `-gr03-lv_mirror_rimage_0    1G lvm
    `-gr03-lv_mirror           1G lvm  /mnt/vol3
vdg                           12G disk
|-vdg1                      11.9G part /
|-vdg14                        3M part
`-vdg15                      124M part /boot/efi
vdh                            2G disk
`-vdh1                         2G part
  |-gr03-lv_mirror_rmeta_1     4M lvm
  | `-gr03-lv_mirror           1G lvm  /mnt/vol3
  `-gr03-lv_mirror_rimage_1    1G lvm
    `-gr03-lv_mirror           1G lvm  /mnt/vol3
vdi                            2G disk
`-vdi1                         2G part
# vgs
  VG   #PV #LV #SN Attr   VSize VFree
  gr01   2   1   0 wz--n- 3.99g 1016.00m
  gr02   2   1   0 wz--n- 3.99g       0
  gr03   2   1   0 wz--n- 3.99g    1.98g
# lvs -o +segtype,devices
  LV        VG   Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert Type    Devices
  lv_linear gr01 -wi-ao---- 3.00g                                                     linear  /dev/vdb1(0)
  lv_linear gr01 -wi-ao---- 3.00g                                                     linear  /dev/vdc1(0)
  lv_stripe gr02 -wi-ao---- 3.99g                                                     striped /dev/vdd1(0),/dev/vde1(0)
  lv_mirror gr03 rwi-aor--- 1.00g                                    100.00           raid1   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
# df -hT /mnt/vol1 /mnt/vol2 /mnt/vol3
Filesystem                 Type  Size  Used Avail Use% Mounted on
/dev/mapper/gr01-lv_linear ext4  2.9G  792K  2.8G   1% /mnt/vol1
/dev/mapper/gr02-lv_stripe ext4  3.9G  1.1M  3.7G   1% /mnt/vol2
/dev/mapper/gr03-lv_mirror ext4  974M  280K  906M   1% /mnt/vol3
```

Добавил d7 в gr01. Одной командой увеличил логический том и ext4 на 1 ГиБ, не размонтируя /mnt/vol1.

```text
# vgextend gr01 /dev/vdi1
  Volume group "gr01" successfully extended
# lvextend -r -L +1G gr01/lv_linear
  File system ext4 found on gr01/lv_linear mounted at /mnt/vol1.
  Size of logical volume gr01/lv_linear changed from 3.00 GiB (768 extents) to 4.00 GiB (1024 extents).
  Extending file system ext4 to 4.00 GiB (4294967296 bytes) on gr01/lv_linear...
resize2fs /dev/gr01/lv_linear
resize2fs 1.47.2 (1-Jan-2025)
Filesystem at /dev/gr01/lv_linear is mounted on /mnt/vol1; on-line resizing required
old_desc_blocks = 1, new_desc_blocks = 1
The filesystem on /dev/gr01/lv_linear is now 1048576 (4k) blocks long.

resize2fs done
  Extended file system ext4 on gr01/lv_linear.
  Logical volume gr01/lv_linear successfully resized.
```

После расширения получил 1024 экстента вместо 768. Вывод команд после изменения

```text
# lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS
NAME                         SIZE TYPE MOUNTPOINTS
sr0                          370K rom
vda                            2G disk
`-vda1                         2G part /mnt/disk1
vdb                            2G disk
`-vdb1                         2G part
  `-gr01-lv_linear             4G lvm  /mnt/vol1
vdc                            2G disk
`-vdc1                         2G part
  `-gr01-lv_linear             4G lvm  /mnt/vol1
vdd                            2G disk
`-vdd1                         2G part
  `-gr02-lv_stripe             4G lvm  /mnt/vol2
vde                            2G disk
`-vde1                         2G part
  `-gr02-lv_stripe             4G lvm  /mnt/vol2
vdf                            2G disk
`-vdf1                         2G part
  |-gr03-lv_mirror_rmeta_0     4M lvm
  | `-gr03-lv_mirror           1G lvm  /mnt/vol3
  `-gr03-lv_mirror_rimage_0    1G lvm
    `-gr03-lv_mirror           1G lvm  /mnt/vol3
vdg                           12G disk
|-vdg1                      11.9G part /
|-vdg14                        3M part
`-vdg15                      124M part /boot/efi
vdh                            2G disk
`-vdh1                         2G part
  |-gr03-lv_mirror_rmeta_1     4M lvm
  | `-gr03-lv_mirror           1G lvm  /mnt/vol3
  `-gr03-lv_mirror_rimage_1    1G lvm
    `-gr03-lv_mirror           1G lvm  /mnt/vol3
vdi                            2G disk
`-vdi1                         2G part
  `-gr01-lv_linear             4G lvm  /mnt/vol1
# vgs
  VG   #PV #LV #SN Attr   VSize  VFree
  gr01   3   1   0 wz--n- <5.99g <1.99g
  gr02   2   1   0 wz--n-  3.99g     0
  gr03   2   1   0 wz--n-  3.99g  1.98g
# lvs -o +segtype,devices
  LV        VG   Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert Type    Devices
  lv_linear gr01 -wi-ao---- 4.00g                                                     linear  /dev/vdb1(0)
  lv_linear gr01 -wi-ao---- 4.00g                                                     linear  /dev/vdc1(0)
  lv_linear gr01 -wi-ao---- 4.00g                                                     linear  /dev/vdi1(0)
  lv_stripe gr02 -wi-ao---- 3.99g                                                     striped /dev/vdd1(0),/dev/vde1(0)
  lv_mirror gr03 rwi-aor--- 1.00g                                    100.00           raid1   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
# df -hT /mnt/vol1 /mnt/vol2 /mnt/vol3
Filesystem                 Type  Size  Used Avail Use% Mounted on
/dev/mapper/gr01-lv_linear ext4  3.9G  792K  3.7G   1% /mnt/vol1
/dev/mapper/gr02-lv_stripe ext4  3.9G  1.1M  3.7G   1% /mnt/vol2
/dev/mapper/gr03-lv_mirror ext4  974M  280K  906M   1% /mnt/vol3
```

В файл `/mnt/vol1/live.txt` записал три строки для проверки снапшота.

## Часть 5. Автоматическое монтирование

Для каждого тома получил UUID командой `findmnt -no UUID /mnt/vol1` с соответствующей точкой монтирования. Добавил записи в /etc/fstab. Указал nofail, чтобы при недоступности одного из томов система продолжила загружаться.

```text
# cat /etc/fstab
PARTUUID=fa6159d0-1def-4585-9286-ac4187b0fdcd / ext4 rw,discard,errors=remount-ro,x-systemd.growfs 0 1
PARTUUID=6f55c1f0-70d5-4bfb-ad3f-748a9e0cb793 /boot/efi vfat defaults,umask=077 0 2
UUID=ea13f15a-c9a9-43b2-9498-99f70344f1c4 /mnt/vol1 ext4 defaults,nofail 0 2
UUID=41996ace-49d0-4796-ad12-f40fb35caf01 /mnt/vol2 ext4 defaults,nofail 0 2
UUID=9442b478-8cf3-4df3-bff2-78fe756a3330 /mnt/vol3 ext4 defaults,nofail 0 2
# systemctl daemon-reload
# umount /mnt/vol1 /mnt/vol2 /mnt/vol3
# mount -a
# findmnt --verify
Success, no errors or warnings detected
```

Перезагрузил ВМ. Проверил все три точки монтирования и записал контрольный файл на зеркало.

```text
# findmnt -M /mnt/vol1
TARGET    SOURCE                     FSTYPE OPTIONS
/mnt/vol1 /dev/mapper/gr01-lv_linear ext4   rw,relatime
# findmnt -M /mnt/vol2
TARGET    SOURCE                     FSTYPE OPTIONS
/mnt/vol2 /dev/mapper/gr02-lv_stripe ext4   rw,relatime,stripe=32
# findmnt -M /mnt/vol3
TARGET    SOURCE                     FSTYPE OPTIONS
/mnt/vol3 /dev/mapper/gr03-lv_mirror ext4   rw,relatime
# df -h /mnt/vol1 /mnt/vol2 /mnt/vol3
Filesystem                  Size  Used Avail Use% Mounted on
/dev/mapper/gr01-lv_linear  3.9G  796K  3.7G   1% /mnt/vol1
/dev/mapper/gr02-lv_stripe  3.9G  1.1M  3.7G   1% /mnt/vol2
/dev/mapper/gr03-lv_mirror  974M  280K  906M   1% /mnt/vol3
# echo 'Mirror test' >/mnt/vol3/lol.txt
# sha256sum /mnt/vol3/lol.txt
0c22be59f765edcfc59cf657ccee00b0efd53fef0d7bde3c2035444972f58365  /mnt/vol3/lol.txt
# sync
```

## Часть 6. Отказоустойчивость и снапшоты

### Сценарий А. Отказ одного диска зеркала

Выключил ВМ. Вместо d6 подключил пустой диск d8 такого же объёма. После загрузки у него оказалось то же имя /dev/vdh. Отличить новый диск можно по серийному номеру lab4d8. ВМ загрузилась, но зеркало не смонтировалось.

```text
vdh                lab4d8     2G
# findmnt -M /mnt/vol3
vol3 is not mounted
Dec 24 04:15:13 linuxlab lvm[302]:   WARNING: VG gr03 is missing PV W7UtxC-lBfi-m8sM-fnv7-JG4j-vls1-4TEdPM (last written to /dev/vdh1).
Dec 24 04:15:22 linuxlab lvm[397]: PV /dev/vdf1 online, VG gr03 incomplete (need 1).
  [unknown]  gr03 lvm2 a-m  <2.00g 1016.00m
  gr03   2   1   0 wz-pn-  3.99g  1.98g
  [lv_mirror_rimage_1] gr03 Iwi---r-p- 1.00g                                                     [unknown](1)
  [lv_mirror_rmeta_1]  gr03 ewi---r-p- 4.00m                                                     [unknown](0)
```

В журнале нашёл UUID пропавшего PV. Вывод `pvs`, `vgs` и `lvs -a -o +devices` до восстановления

```text
# pvs
  PV         VG   Fmt  Attr PSize  PFree
  /dev/vdb1  gr01 lvm2 a--  <2.00g       0
  /dev/vdc1  gr01 lvm2 a--  <2.00g       0
  /dev/vdd1  gr02 lvm2 a--  <2.00g       0
  /dev/vde1  gr02 lvm2 a--  <2.00g       0
  /dev/vdf1  gr03 lvm2 a--  <2.00g 1016.00m
  /dev/vdi1  gr01 lvm2 a--  <2.00g   <1.99g
  [unknown]  gr03 lvm2 a-m  <2.00g 1016.00m
# vgs
  VG   #PV #LV #SN Attr   VSize  VFree
  gr01   3   1   0 wz--n- <5.99g <1.99g
  gr02   2   1   0 wz--n-  3.99g     0
  gr03   2   1   0 wz-pn-  3.99g  1.98g
# lvs -a -o +devices
  LV                   VG   Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert Devices
  lv_linear            gr01 -wi-ao---- 4.00g                                                     /dev/vdb1(0)
  lv_linear            gr01 -wi-ao---- 4.00g                                                     /dev/vdc1(0)
  lv_linear            gr01 -wi-ao---- 4.00g                                                     /dev/vdi1(0)
  lv_stripe            gr02 -wi-ao---- 3.99g                                                     /dev/vdd1(0),/dev/vde1(0)
  lv_mirror            gr03 rwi---r-p- 1.00g                                                     lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
  [lv_mirror_rimage_0] gr03 Iwi---r--- 1.00g                                                     /dev/vdf1(1)
  [lv_mirror_rimage_1] gr03 Iwi---r-p- 1.00g                                                     [unknown](1)
  [lv_mirror_rmeta_0]  gr03 ewi---r--- 4.00m                                                     /dev/vdf1(0)
  [lv_mirror_rmeta_1]  gr03 ewi---r-p- 4.00m                                                     [unknown](0)
```

Активировал группу в аварийном режиме. После монтирования прочитал файл и проверил его контрольную сумму.

```text
# vgchange -ay --activationmode degraded gr03
  WARNING: Couldn't find device with uuid W7UtxC-lBfi-m8sM-fnv7-JG4j-vls1-4TEdPM.
  WARNING: VG gr03 is missing PV W7UtxC-lBfi-m8sM-fnv7-JG4j-vls1-4TEdPM (last written to /dev/vdh1).
  1 logical volume(s) in volume group "gr03" now active
# mountpoint -q /mnt/vol3
# mount /mnt/vol3
# cat /mnt/vol3/lol.txt
Mirror test
# sha256sum /mnt/vol3/lol.txt
0c22be59f765edcfc59cf657ccee00b0efd53fef0d7bde3c2035444972f58365  /mnt/vol3/lol.txt
```

Создал на d8 раздел типа Linux LVM и физический том. Добавил его в gr03, восстановил зеркало и убрал сведения об отсутствующем PV.

```text
# fdisk /dev/vdh
`-vdh1 Linux LVM
# pvcreate /dev/vdh1
# vgextend gr03 /dev/vdh1
# lvconvert -y --repair gr03/lv_mirror /dev/vdh1
  Faulty devices in gr03/lv_mirror successfully replaced.
# vgreduce --removemissing gr03
  Wrote out consistent volume group gr03.
```

После синхронизации получил две копии на vdf1 и vdh1. Контрольная сумма файла осталась прежней.

```text
# lvs -a -o name,copy_percent,devices gr03
  LV                   Cpy%Sync Devices
  lv_mirror            100.00   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
  [lv_mirror_rimage_0]          /dev/vdf1(1)
  [lv_mirror_rimage_1]          /dev/vdh1(1)
  [lv_mirror_rmeta_0]           /dev/vdf1(0)
  [lv_mirror_rmeta_1]           /dev/vdh1(0)
# sha256sum /mnt/vol3/lol.txt
0c22be59f765edcfc59cf657ccee00b0efd53fef0d7bde3c2035444972f58365  /mnt/vol3/lol.txt
```

### Сценарий Б. Снапшот во время записи

Вместо второй консоли запустил фоновый цикл. Каждые три секунды он добавлял в файл дату и время.

```bash
(while true; do date >>/mnt/vol1/live.txt; sleep 3; done) &
writer=$!
```

Проверил свободное место в gr01. Создал снапшот snap1 на 1 ГиБ и смонтировал его только для чтения.

```text
# vgs gr01
  VG   #PV #LV #SN Attr   VSize  VFree
  gr01   3   1   0 wz--n- <5.99g <1.99g
# tail /mnt/vol1/live.txt
one
two
three
Thu Dec 24 04:16:35 MSK 2026
Thu Dec 24 04:16:38 MSK 2026
Thu Dec 24 04:16:41 MSK 2026
# lvcreate -L 1G -s -n snap1 gr01/lv_linear
  Logical volume "snap1" created.
# mkdir -p /mnt/snap
# mount -o ro /dev/gr01/snap1 /mnt/snap
# findmnt -M /mnt/snap
TARGET    SOURCE                 FSTYPE OPTIONS
/mnt/snap /dev/mapper/gr01-snap1 ext4   ro,relatime
```

Остановил фоновую запись командой `kill "$writer"`. 

```text
# wc -l /mnt/snap/live.txt /mnt/vol1/live.txt
  6 /mnt/snap/live.txt
  9 /mnt/vol1/live.txt
 15 total
# diff /mnt/snap/live.txt /mnt/vol1/live.txt
6a7,9
> Thu Dec 24 04:16:44 MSK 2026
> Thu Dec 24 04:16:47 MSK 2026
> Thu Dec 24 04:16:50 MSK 2026
# cp /mnt/snap/live.txt snapshot.txt
# cp /mnt/vol1/live.txt original.txt
# umount /mnt/snap
# lvremove -y gr01/snap1
  Logical volume "snap1" successfully removed.
# lvs
  LV        VG   Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert
  lv_linear gr01 -wi-ao---- 4.00g
  lv_stripe gr02 -wi-ao---- 3.99g
  lv_mirror gr03 rwi-aor--- 1.00g                                    100.00
```

В момент создания снимка было 6 строк. В оригинал после этого добавились ещё 3 строки. В выводе diff запись `6a7,9` означает, что после шестой строки первого файла нужно добавить строки 7–9 второго.

В первом журнале видна ошибка предварительной проверки wipefs. Для проверки сигнатур заменил короткий ключ -o на --output TYPE и проверил исправленную команду на остальных дисках. 

## Часть 7. Доработка скрипта инвентаризации

К прошлому отчёту добавил диски, разделы, файловые системы, точки монтирования и LVM. Для дисков отдельно вывел размер логического сектора и количество 512-байтовых секторов.

Содержимое [`script_passport_v4.sh`](script_passport_v4.sh)

```bash
#!/bin/bash

REPORT_FILE="${1:-PASSPORT/inventory.txt}"
TMP_DIR=""
umask 077
LOG_FILE="PASSPORT/log/report.log"
SUDO=""
PRIV_MODE="root"
HAS_LASTLOG2=1

usage() {
    echo "Использование: $0 [-h|--help] [файл_отчёта]"
    echo "По умолчанию отчёт сохраняется в PASSPORT/inventory.txt"
}

die() {
    echo "Ошибка: $1" >&2
    exit "${2:-1}"
}

cleanup() {
    if [[ -n $TMP_DIR ]]; then rm -rf -- "$TMP_DIR"; fi
}

check_privileges() {
    if [ "$(id -u)" -eq 0 ]; then
        SUDO=""
        PRIV_MODE="root"
        return
    fi

    if command -v sudo &>/dev/null && id -nG | grep -qw sudo; then
        sudo -v || die "не удалось получить права sudo"
        SUDO="sudo"
        PRIV_MODE="sudo ($(whoami))"
    else
        die "нужны права root или членство в группе sudo"
    fi
}

check_tool() {
    local tool=$1
    local pkg=$2
    local opt=${3:-0}

    if ! command -v "$tool" &>/dev/null; then
        if [ "$opt" -eq 1 ]; then
            echo "Предупреждение: $tool не найден (пакет $pkg)." >&2
            return 1
        fi
        die "не найдена утилита $tool (установите пакет $pkg)"
    fi
    return 0
}

write_section() {
    echo "=== $1 ===" >> "$REPORT_FILE"
    cat >> "$REPORT_FILE"
    echo "" >> "$REPORT_FILE"
}

log_run() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') | v4 | user=$(whoami) | mode=$PRIV_MODE | file=$REPORT_FILE" >> "$LOG_FILE"
}

# Этап 0. Аргументы, права и зависимости
if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
    usage
    exit 0
fi

export LC_ALL=C
export PATH="$PATH:/usr/sbin:/sbin"
trap 'cleanup; exit 130' INT TERM
trap cleanup EXIT

check_privileges

for item in "uname:coreutils" "lscpu:util-linux" "lspci:pciutils" "dmidecode:dmidecode" \
            "getent:libc-bin" "chage:passwd" "sshd:openssh-server" "ps:procps" "find:findutils"; do
    check_tool "${item%%:*}" "${item##*:}"
done

check_tool lastlog2 lastlog2 1 || HAS_LASTLOG2=0

TMP_DIR=$(mktemp -d) || die "mktemp"
mkdir -p "$(dirname "$LOG_FILE")" "$(dirname "$REPORT_FILE")" || die "mkdir"
set -e

# Этап 1. Сбор сырых данных
date > "$TMP_DIR/date.tmp"
hostname > "$TMP_DIR/hostname.tmp"
whoami > "$TMP_DIR/whoami.tmp"
who > "$TMP_DIR/who.tmp"
pwd > "$TMP_DIR/pwd.tmp"
ls -la > "$TMP_DIR/ls.tmp"

uname -srm > "$TMP_DIR/uname.tmp"
grep '^PRETTY_NAME=' /etc/os-release | cut -d= -f2 | tr -d '"' > "$TMP_DIR/os.tmp"
LC_ALL=C lscpu > "$TMP_DIR/lscpu.tmp"
grep '^MemTotal:' /proc/meminfo > "$TMP_DIR/mem.tmp"
$SUDO dmidecode -t baseboard > "$TMP_DIR/board.tmp" 2>/dev/null || true
$SUDO dmidecode -t bios > "$TMP_DIR/bios.tmp" 2>/dev/null || true
lspci > "$TMP_DIR/lspci.tmp"

getent passwd > "$TMP_DIR/passwd.tmp"
awk -F: '$3 == 0 || ($3 >= 1000 && $3 != 65534) {print $1 ":" $3}' "$TMP_DIR/passwd.tmp" > "$TMP_DIR/users.tmp"

$SUDO sshd -T > "$TMP_DIR/sshd_t.tmp" 2>/dev/null || die "sshd -T"
grep -HnEv '^[[:space:]]*(#|$)' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null > "$TMP_DIR/sshd_cfg.tmp" || true

ps -eo pid,ppid,user,%mem,comm --sort=-%mem | head -n 6 > "$TMP_DIR/procs.tmp"
$SUDO awk -F: '$2 == "" {print $1}' /etc/shadow > "$TMP_DIR/empty_pass.tmp"
awk -F: '$3 == 0 && $1 != "root" {print $1}' "$TMP_DIR/passwd.tmp" > "$TMP_DIR/uid0.tmp"
find /usr/bin /usr/sbin -type f -perm -4000 -ls 2>/dev/null | sort -k11 > "$TMP_DIR/suid.tmp"

{
    lsblk -dne7 -o NAME,SIZE,LOG-SEC,MODEL
    while read -r dev type; do
        if [[ $type == disk ]]; then
            echo "$dev sector=$($SUDO blockdev --getss "$dev") count512=$($SUDO blockdev --getsz "$dev")"
        fi
    done < <(lsblk -dnpo NAME,TYPE)
} > "$TMP_DIR/disks"
lsblk -P -o NAME,PKNAME,SIZE,PTTYPE,PARTUUID,TYPE | sed 's/=""/="—"/g' > "$TMP_DIR/parts"
{ lsblk -P -o NAME,FSTYPE,UUID,LABEL,SIZE,FSUSED,FSUSE% | sed 's/=""/="—"/g'; df -hT -x tmpfs -x devtmpfs; } > "$TMP_DIR/fs"
{
    findmnt --real -o SOURCE,TARGET,FSTYPE,OPTIONS
    while read -r target; do
        findmnt -M "$target" >/dev/null || echo "Не смонтировано: $target"
    done < <(findmnt --fstab -rn -o TARGET -t noswap)
} > "$TMP_DIR/mount"
if command -v pvs >/dev/null && [[ -n $($SUDO pvs --noheadings 2>/dev/null) ]]; then
    {
        $SUDO pvs --separator '|' -o pv_name,vg_name,pv_size,pv_free
        $SUDO vgs --separator '|' -o vg_name,vg_size,vg_free
        $SUDO lvs -a --separator '|' -o lv_name,vg_name,lv_size,segtype,devices
    } > "$TMP_DIR/lvm"
else
    echo "LVM не используется" > "$TMP_DIR/lvm"
fi
# Этап 2. Формирование отчёта
cat > "$REPORT_FILE" <<EOF
ПАСПОРТ СИСТЕМЫ И АУДИТ БЕЗОПАСНОСТИ (v4)
Для работы требуются права root или sudo. Режим запуска: $PRIV_MODE

EOF

write_section "1. Хост и пользователь" <<EOF
Дата: $(cat "$TMP_DIR/date.tmp")
Хост: $(cat "$TMP_DIR/hostname.tmp")
Пользователь: $(cat "$TMP_DIR/whoami.tmp")
Активные сессии:
$(cat "$TMP_DIR/who.tmp")
EOF

write_section "2. ОС и ядро" <<EOF
Ядро: $(cat "$TMP_DIR/uname.tmp")
ОС: $(cat "$TMP_DIR/os.tmp")
EOF

cpu_model=$(awk -F: '/^Model name:/ {gsub(/^[ \t]+/, "", $2); print $2}' "$TMP_DIR/lscpu.tmp")
cpu_cores=$(awk -F: '/^CPU\(s\):/ {gsub(/^[ \t]+/, "", $2); print $2}' "$TMP_DIR/lscpu.tmp")
board_name=$(awk -F: '/Product Name:/ {gsub(/^[ \t]+/, "", $2); print $2; exit}' "$TMP_DIR/board.tmp")
bios_ver=$(awk -F: '/Version:/ {gsub(/^[ \t]+/, "", $2); print $2; exit}' "$TMP_DIR/bios.tmp")

write_section "3. Оборудование" <<EOF
CPU: ${cpu_model:-нет данных} (ядер: ${cpu_cores:-нет данных})
RAM: $(awk '{print $2, $3}' "$TMP_DIR/mem.tmp")
Плата: ${board_name:-нет данных}, BIOS: ${bios_ver:-нет данных}
EOF

write_section "4. Устройства PCI" < "$TMP_DIR/lspci.tmp"

write_section "5. Текущий каталог" <<EOF
Каталог: $(cat "$TMP_DIR/pwd.tmp")
$(cat "$TMP_DIR/ls.tmp")
EOF

{
    while IFS=: read -r u uid; do
        groups=$(id -nG "$u" 2>/dev/null)
        pass_date=$($SUDO env LC_ALL=C chage -l "$u" 2>/dev/null | awk -F': ' '/Last password change/ {print $2}')
        last_in="нет данных"
        if [ "$HAS_LASTLOG2" -eq 1 ]; then
            ll=$($SUDO env LC_ALL=C lastlog2 -u "$u" 2>/dev/null | sed -n '2p')
            if [ -n "$ll" ] && ! echo "$ll" | grep -q "Never logged in"; then
                last_in=$(echo "$ll" | awk 'NF>=7 {print $(NF-5),$(NF-4),$(NF-3),$(NF-2),$(NF-1),$NF}' )
            fi
        fi
        if [[ $last_in == "нет данных" ]]; then
            stamp=$($SUDO lslogins --noheadings -o LAST-LOGIN -l "$u" 2>/dev/null || :)
            last_in=${stamp:-нет данных}
        fi
        echo "$u (UID $uid) | группы: $groups | вход: $last_in | смена пароля: ${pass_date:-нет данных}"
    done < "$TMP_DIR/users.tmp"
} | write_section "6. Пользователи"

{
    for p in permitrootlogin port logingracetime maxauthtries passwordauthentication pubkeyauthentication; do
        val=$(awk -v k="$p" 'tolower($1)==k {print $2; exit}' "$TMP_DIR/sshd_t.tmp")
        src=$(grep -iE ":[[:space:]]*$p[[:space:]]+" "$TMP_DIR/sshd_cfg.tmp" | head -n 1)
        if [ -n "$src" ]; then
            echo "$p = $val (задан явно: $src)"
        else
            echo "$p = $val (по умолчанию)"
        fi
    done
} | write_section "7. Параметры sshd"

write_section "8. Топ-5 процессов по памяти" < "$TMP_DIR/procs.tmp"

{
    echo "Пустой пароль в /etc/shadow:"
    [ -s "$TMP_DIR/empty_pass.tmp" ] && cat "$TMP_DIR/empty_pass.tmp" || echo "  нет"
    echo "Пользователи с UID 0 (кроме root):"
    [ -s "$TMP_DIR/uid0.tmp" ] && cat "$TMP_DIR/uid0.tmp" || echo "  нет"
} | write_section "9. Подозрительные учётные записи"

write_section "10. Файлы с suid в /usr/bin и /usr/sbin" < "$TMP_DIR/suid.tmp"

write_section "11. Диски" < "$TMP_DIR/disks"
write_section "12. Разделы" < "$TMP_DIR/parts"
write_section "13. Файловые системы" < "$TMP_DIR/fs"
write_section "14. Точки монтирования" < "$TMP_DIR/mount"
write_section "15. LVM" < "$TMP_DIR/lvm"

# Этап 3. Лог и очистка
log_run
cleanup
echo "Готово: $REPORT_FILE"
```

До создания PV запустил скрипт с параметром `PASSPORT/without_lvm.txt`. Конец `PASSPORT/without_lvm.txt` и проверка от пользователя u4

```text
=== 15. LVM ===
LVM не используется


# runuser -u u4 -- ./script_passport_v4.sh
Ошибка: нужны права root или членство в группе sudo
exit code = 1
```

Содержимое `PASSPORT/inventory.txt`

```text
ПАСПОРТ СИСТЕМЫ И АУДИТ БЕЗОПАСНОСТИ (v4)
Для работы требуются права root или sudo. Режим запуска: root

=== 1. Хост и пользователь ===
Дата: Thu Dec 24 04:16:55 MSK 2026
Хост: linuxlab
Пользователь: root
Активные сессии:
runner   sshd         Dec 24 04:16 (10.0.2.2)

=== 2. ОС и ядро ===
Ядро: Linux 6.12.122+deb13-cloud-amd64 x86_64
ОС: Debian GNU/Linux 13 (trixie)

=== 3. Оборудование ===
CPU: QEMU TCG CPU version 2.5+ (ядер: 2)
RAM: 2572376 kB
Плата: нет данных, BIOS: 1.16.3-debian-1.16.3-2

=== 4. Устройства PCI ===
00:00.0 Host bridge: Intel Corporation 440FX - 82441FX PMC [Natoma] (rev 02)
00:01.0 ISA bridge: Intel Corporation 82371SB PIIX3 ISA [Natoma/Triton II]
00:01.1 IDE interface: Intel Corporation 82371SB PIIX3 IDE [Natoma/Triton II]
00:01.3 Bridge: Intel Corporation 82371AB/EB/MB PIIX4 ACPI (rev 03)
00:02.0 VGA compatible controller: Device 1234:1111 (rev 02)
00:03.0 Ethernet controller: Red Hat, Inc. Virtio network device
00:04.0 SCSI storage controller: Red Hat, Inc. Virtio block device
00:05.0 SCSI storage controller: Red Hat, Inc. Virtio block device
00:06.0 SCSI storage controller: Red Hat, Inc. Virtio block device
00:07.0 SCSI storage controller: Red Hat, Inc. Virtio block device
00:08.0 SCSI storage controller: Red Hat, Inc. Virtio block device
00:09.0 SCSI storage controller: Red Hat, Inc. Virtio block device
00:0a.0 SCSI storage controller: Red Hat, Inc. Virtio block device
00:0b.0 SCSI storage controller: Red Hat, Inc. Virtio block device
00:0c.0 SCSI storage controller: Red Hat, Inc. Virtio block device

=== 5. Текущий каталог ===
Каталог: /opt/lab_04
total 48
drwxr-xr-x 4 root root 4096 Dec 24 04:16 .
drwxr-xr-x 7 root root 4096 Dec 24 04:08 ..
drwx------ 3 root root 4096 Dec 24 04:11 PASSPORT
-rw-r--r-- 1 root root   12 Dec 24 04:11 lol.txt
-rw-r--r-- 1 root root  188 Dec 24 04:16 original.txt
drwxr-xr-x 2 root root 4096 Dec 24 04:06 output
-rwxr-xr-x 1 root root 8664 Dec 24 04:06 script_passport_v4.sh
-rw-r--r-- 1 root root  101 Dec 24 04:16 snapshot.txt
-rwxr-xr-x 1 root root 5481 Dec 24 04:11 storage.sh

=== 6. Пользователи ===
root (UID 0) | группы: root | вход: 02:45 | смена пароля: Dec 23, 2026
runner (UID 1000) | группы: runner | вход: Thu Dec 24 04:16:54 +0300 2026 | смена пароля: Dec 23, 2026
za-1 (UID 1001) | группы: za-1 sudo users | вход: Thu Dec 24 02:47:40 +0300 2026 | смена пароля: Dec 23, 2026
u1 (UID 1002) | группы: u1 project | вход: Thu Dec 24 02:45:28 +0300 2026 | смена пароля: Dec 23, 2026
u2 (UID 1003) | группы: u2 project | вход: нет данных | смена пароля: Dec 23, 2026
u3 (UID 1004) | группы: u3 project | вход: Thu Dec 24 02:45:35 +0300 2026 | смена пароля: Dec 23, 2026
u4 (UID 1005) | группы: u4 readers | вход: нет данных | смена пароля: Dec 23, 2026
u5 (UID 1006) | группы: u5 readers | вход: нет данных | смена пароля: Dec 23, 2026

=== 7. Параметры sshd ===
permitrootlogin = no (задан явно: /etc/ssh/sshd_config.d/00-lab.conf:1:PermitRootLogin no)
port = 22 (по умолчанию)
logingracetime = 30 (задан явно: /etc/ssh/sshd_config.d/00-lab.conf:7:LoginGraceTime 30)
maxauthtries = 2 (задан явно: /etc/ssh/sshd_config.d/00-lab.conf:6:MaxAuthTries 2)
passwordauthentication = no (задан явно: /etc/ssh/sshd_config:57:PasswordAuthentication no)
pubkeyauthentication = yes (задан явно: /etc/ssh/sshd_config.d/00-lab.conf:2:PubkeyAuthentication yes)

=== 8. Топ-5 процессов по памяти ===
    PID    PPID USER     %MEM COMMAND
    808       1 root      0.8 dmeventd
    721       1 root      0.8 unattended-upgr
    307       1 root      0.5 systemd-journal
    353       1 systemd+  0.5 systemd-resolve
      1       0 root      0.5 systemd

=== 9. Подозрительные учётные записи ===
Пустой пароль в /etc/shadow:
  нет
Пользователи с UID 0 (кроме root):
  нет

=== 10. Файлы с suid в /usr/bin и /usr/sbin ===
     3907     72 -rwsr-xr-x   1 root     root        70632 Dec 15 19:18 /usr/bin/chfn
     3909     52 -rwsr-xr-x   1 root     root        52808 Dec 15 19:18 /usr/bin/chsh
     3916     88 -rwsr-xr-x   1 root     root        88248 Dec 15 19:18 /usr/bin/gpasswd
     3381     72 -rwsr-xr-x   1 root     root        72072 Jul 31 18:34 /usr/bin/mount
     2741     20 -rwsr-xr-x   1 root     root        18816 Jul 31 18:34 /usr/bin/newgrp
     3918    120 -rwsr-xr-x   1 root     root       121656 Dec 15 19:18 /usr/bin/passwd
     4297     84 -rwsr-xr-x   1 root     root        84360 Jul 31 18:34 /usr/bin/su
    12397    304 -rwsr-xr-x   1 root     root       310552 Sep 29 17:02 /usr/bin/sudo
     3382     56 -rwsr-xr-x   1 root     root        55688 Jul 31 18:34 /usr/bin/umount

=== 11. Диски ===
sr0  370K    2048 QEMU DVD-ROM
vda    2G     512
vdb    2G     512
vdc    2G     512
vdd    2G     512
vde    2G     512
vdf    2G     512
vdg   12G     512
vdh    2G     512
vdi    2G     512
/dev/vda sector=512 count512=4194304
/dev/vdb sector=512 count512=4194304
/dev/vdc sector=512 count512=4194304
/dev/vdd sector=512 count512=4194304
/dev/vde sector=512 count512=4194304
/dev/vdf sector=512 count512=4194304
/dev/vdg sector=512 count512=25165824
/dev/vdh sector=512 count512=4194304
/dev/vdi sector=512 count512=4194304

=== 12. Разделы ===
NAME="sr0" PKNAME="—" SIZE="370K" PTTYPE="—" PARTUUID="—" TYPE="rom"
NAME="vda" PKNAME="—" SIZE="2G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vda1" PKNAME="vda" SIZE="2G" PTTYPE="gpt" PARTUUID="a5d792e8-3179-499b-a4fc-6e6d507c0f13" TYPE="part"
NAME="vdb" PKNAME="—" SIZE="2G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vdb1" PKNAME="vdb" SIZE="2G" PTTYPE="gpt" PARTUUID="9bdbb53a-9e03-4236-b259-b7a54e4a8f34" TYPE="part"
NAME="gr01-lv_linear" PKNAME="vdb1" SIZE="4G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="vdc" PKNAME="—" SIZE="2G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vdc1" PKNAME="vdc" SIZE="2G" PTTYPE="gpt" PARTUUID="df98593b-b7b9-4ae2-a397-c55994635996" TYPE="part"
NAME="gr01-lv_linear" PKNAME="vdc1" SIZE="4G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="vdd" PKNAME="—" SIZE="2G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vdd1" PKNAME="vdd" SIZE="2G" PTTYPE="gpt" PARTUUID="acaffd67-a7e0-4f86-94f2-0ea03a5e231a" TYPE="part"
NAME="gr02-lv_stripe" PKNAME="vdd1" SIZE="4G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="vde" PKNAME="—" SIZE="2G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vde1" PKNAME="vde" SIZE="2G" PTTYPE="gpt" PARTUUID="16a82a4f-b6ed-4b5f-b8b2-3a7620086089" TYPE="part"
NAME="gr02-lv_stripe" PKNAME="vde1" SIZE="4G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="vdf" PKNAME="—" SIZE="2G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vdf1" PKNAME="vdf" SIZE="2G" PTTYPE="gpt" PARTUUID="ed4a12de-48bc-4e73-864a-ac01148ac1b0" TYPE="part"
NAME="gr03-lv_mirror_rmeta_0" PKNAME="vdf1" SIZE="4M" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="gr03-lv_mirror" PKNAME="dm-2" SIZE="1G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="gr03-lv_mirror_rimage_0" PKNAME="vdf1" SIZE="1G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="gr03-lv_mirror" PKNAME="dm-3" SIZE="1G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="vdg" PKNAME="—" SIZE="12G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vdg1" PKNAME="vdg" SIZE="11.9G" PTTYPE="gpt" PARTUUID="fa6159d0-1def-4585-9286-ac4187b0fdcd" TYPE="part"
NAME="vdg14" PKNAME="vdg" SIZE="3M" PTTYPE="gpt" PARTUUID="0de4940b-3791-4537-8c2a-5396822a4b61" TYPE="part"
NAME="vdg15" PKNAME="vdg" SIZE="124M" PTTYPE="gpt" PARTUUID="6f55c1f0-70d5-4bfb-ad3f-748a9e0cb793" TYPE="part"
NAME="vdh" PKNAME="—" SIZE="2G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vdh1" PKNAME="vdh" SIZE="2G" PTTYPE="gpt" PARTUUID="40fb5d75-a29f-4064-8de1-26ef810c32c7" TYPE="part"
NAME="gr03-lv_mirror_rmeta_1" PKNAME="vdh1" SIZE="4M" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="gr03-lv_mirror" PKNAME="dm-9" SIZE="1G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="gr03-lv_mirror_rimage_1" PKNAME="vdh1" SIZE="1G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="gr03-lv_mirror" PKNAME="dm-10" SIZE="1G" PTTYPE="—" PARTUUID="—" TYPE="lvm"
NAME="vdi" PKNAME="—" SIZE="2G" PTTYPE="gpt" PARTUUID="—" TYPE="disk"
NAME="vdi1" PKNAME="vdi" SIZE="2G" PTTYPE="gpt" PARTUUID="0d1160d4-87f5-4e01-a8dd-b71e3a0862f8" TYPE="part"
NAME="gr01-lv_linear" PKNAME="vdi1" SIZE="4G" PTTYPE="—" PARTUUID="—" TYPE="lvm"

=== 13. Файловые системы ===
NAME="sr0" FSTYPE="iso9660" UUID="2026-12-24-02-36-54-00" LABEL="cidata" SIZE="370K" FSUSED="—" FSUSE%="—"
NAME="vda" FSTYPE="—" UUID="—" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vda1" FSTYPE="ext4" UUID="767ebe37-efed-42e4-877e-ef60db3b6140" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vdb" FSTYPE="—" UUID="—" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vdb1" FSTYPE="LVM2_member" UUID="aSLCZG-Wctv-PpRu-z4An-lRKS-d119-FETb8b" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="gr01-lv_linear" FSTYPE="ext4" UUID="ea13f15a-c9a9-43b2-9498-99f70344f1c4" LABEL="—" SIZE="4G" FSUSED="796K" FSUSE%="0%"
NAME="vdc" FSTYPE="—" UUID="—" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vdc1" FSTYPE="LVM2_member" UUID="T4satZ-LU6X-y7O5-6Ngo-FXIT-HpWA-Se7P64" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="gr01-lv_linear" FSTYPE="ext4" UUID="ea13f15a-c9a9-43b2-9498-99f70344f1c4" LABEL="—" SIZE="4G" FSUSED="796K" FSUSE%="0%"
NAME="vdd" FSTYPE="—" UUID="—" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vdd1" FSTYPE="LVM2_member" UUID="P3IK1r-jAgx-cmhe-XnIL-gwDp-sLAS-HRRF5Y" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="gr02-lv_stripe" FSTYPE="ext4" UUID="41996ace-49d0-4796-ad12-f40fb35caf01" LABEL="—" SIZE="4G" FSUSED="1M" FSUSE%="0%"
NAME="vde" FSTYPE="—" UUID="—" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vde1" FSTYPE="LVM2_member" UUID="rKRXSe-2x1G-wdME-w25h-rifZ-m107-caJp30" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="gr02-lv_stripe" FSTYPE="ext4" UUID="41996ace-49d0-4796-ad12-f40fb35caf01" LABEL="—" SIZE="4G" FSUSED="1M" FSUSE%="0%"
NAME="vdf" FSTYPE="—" UUID="—" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vdf1" FSTYPE="LVM2_member" UUID="vXDGH3-XwNa-BnhG-SKYM-ciOx-1NZA-lquqKL" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="gr03-lv_mirror_rmeta_0" FSTYPE="—" UUID="—" LABEL="—" SIZE="4M" FSUSED="—" FSUSE%="—"
NAME="gr03-lv_mirror" FSTYPE="ext4" UUID="9442b478-8cf3-4df3-bff2-78fe756a3330" LABEL="—" SIZE="1G" FSUSED="284K" FSUSE%="0%"
NAME="gr03-lv_mirror_rimage_0" FSTYPE="—" UUID="—" LABEL="—" SIZE="1G" FSUSED="—" FSUSE%="—"
NAME="gr03-lv_mirror" FSTYPE="ext4" UUID="9442b478-8cf3-4df3-bff2-78fe756a3330" LABEL="—" SIZE="1G" FSUSED="284K" FSUSE%="0%"
NAME="vdg" FSTYPE="—" UUID="—" LABEL="—" SIZE="12G" FSUSED="—" FSUSE%="—"
NAME="vdg1" FSTYPE="ext4" UUID="f7fa76b9-de47-4ac4-a505-a77ff67a5067" LABEL="—" SIZE="11.9G" FSUSED="3.7G" FSUSE%="32%"
NAME="vdg14" FSTYPE="—" UUID="—" LABEL="—" SIZE="3M" FSUSED="—" FSUSE%="—"
NAME="vdg15" FSTYPE="vfat" UUID="B02D-2F85" LABEL="—" SIZE="124M" FSUSED="8.9M" FSUSE%="7%"
NAME="vdh" FSTYPE="—" UUID="—" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vdh1" FSTYPE="LVM2_member" UUID="M71rIB-V08M-Mxwr-IbjW-zFup-kHWU-89xq0o" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="gr03-lv_mirror_rmeta_1" FSTYPE="—" UUID="—" LABEL="—" SIZE="4M" FSUSED="—" FSUSE%="—"
NAME="gr03-lv_mirror" FSTYPE="ext4" UUID="9442b478-8cf3-4df3-bff2-78fe756a3330" LABEL="—" SIZE="1G" FSUSED="284K" FSUSE%="0%"
NAME="gr03-lv_mirror_rimage_1" FSTYPE="—" UUID="—" LABEL="—" SIZE="1G" FSUSED="—" FSUSE%="—"
NAME="gr03-lv_mirror" FSTYPE="ext4" UUID="9442b478-8cf3-4df3-bff2-78fe756a3330" LABEL="—" SIZE="1G" FSUSED="284K" FSUSE%="0%"
NAME="vdi" FSTYPE="—" UUID="—" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="vdi1" FSTYPE="LVM2_member" UUID="gdg7gY-YLmD-7h2d-ynmS-Sevp-cRqG-fVE2Rb" LABEL="—" SIZE="2G" FSUSED="—" FSUSE%="—"
NAME="gr01-lv_linear" FSTYPE="ext4" UUID="ea13f15a-c9a9-43b2-9498-99f70344f1c4" LABEL="—" SIZE="4G" FSUSED="796K" FSUSE%="0%"
Filesystem                 Type  Size  Used Avail Use% Mounted on
/dev/vdg1                  ext4   12G  3.7G  7.4G  34% /
/dev/mapper/gr01-lv_linear ext4  3.9G  796K  3.7G   1% /mnt/vol1
/dev/mapper/gr02-lv_stripe ext4  3.9G  1.1M  3.7G   1% /mnt/vol2
/dev/vdg15                 vfat  124M  8.9M  115M   8% /boot/efi
/dev/mapper/gr03-lv_mirror ext4  974M  284K  906M   1% /mnt/vol3

=== 14. Точки монтирования ===
SOURCE                     TARGET      FSTYPE OPTIONS
/dev/vdg1                  /           ext4   rw,relatime,discard,errors=remount-ro
/dev/mapper/gr01-lv_linear |-/mnt/vol1 ext4   rw,relatime
/dev/mapper/gr02-lv_stripe |-/mnt/vol2 ext4   rw,relatime,stripe=32
/dev/vdg15                 |-/boot/efi vfat   rw,relatime,fmask=0077,dmask=0077,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro
/dev/mapper/gr03-lv_mirror `-/mnt/vol3 ext4   rw,relatime

=== 15. LVM ===
  PV|VG|PSize|PFree
  /dev/vdb1|gr01|<2.00g|0
  /dev/vdc1|gr01|<2.00g|0
  /dev/vdd1|gr02|<2.00g|0
  /dev/vde1|gr02|<2.00g|0
  /dev/vdf1|gr03|<2.00g|1016.00m
  /dev/vdh1|gr03|<2.00g|1016.00m
  /dev/vdi1|gr01|<2.00g|<1.99g
  VG|VSize|VFree
  gr01|<5.99g|<1.99g
  gr02|3.99g|0
  gr03|3.99g|1.98g
  LV|VG|LSize|Type|Devices
  lv_linear|gr01|4.00g|linear|/dev/vdb1(0)
  lv_linear|gr01|4.00g|linear|/dev/vdc1(0)
  lv_linear|gr01|4.00g|linear|/dev/vdi1(0)
  lv_stripe|gr02|3.99g|striped|/dev/vdd1(0),/dev/vde1(0)
  lv_mirror|gr03|1.00g|raid1|lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
  [lv_mirror_rimage_0]|gr03|1.00g|linear|/dev/vdf1(1)
  [lv_mirror_rimage_1]|gr03|1.00g|linear|/dev/vdh1(1)
  [lv_mirror_rmeta_0]|gr03|4.00m|linear|/dev/vdf1(0)
  [lv_mirror_rmeta_1]|gr03|4.00m|linear|/dev/vdh1(0)
```

Содержимое [`PASSPORT/log/report.log`](PASSPORT/log/report.log)

```text
2026-12-24 04:11:18 | v4 | user=root | mode=root | file=PASSPORT/without_lvm.txt
2026-12-24 04:17:01 | v4 | user=root | mode=root | file=PASSPORT/inventory.txt
```

## Ответы на контрольные вопросы

1. Inode — запись с метаданными файла. В ней есть тип, права, UID, GID, размер, времена, количество жёстких ссылок и информация о расположении данных. Имя хранится в каталоге.

2. Блок — единица размещения данных в ФС. Сектор относится к блочному устройству. В работе блок ext4 занимает 4096 байт, то есть 8 секторов по 512 байт.

3. Размонтировал ФС, через fdisk пересоздал запись с прежним началом 2048 и увеличенной правой границей. Сохранил сигнатуру, проверил ФС через e2fsck и расширил через resize2fs. Если изменить начало раздела, старые данные окажутся по другим смещениям относительно начала раздела.

4. Имя устройства зависит от порядка обнаружения дисков. UUID указывает на конкретную ФС, путь LVM — на именованный том. Опция nofail позволяет продолжить загрузку при недоступности тома.

5. В linear диапазоны расположены последовательно. В striped полосы идут по очереди на разные устройства. Потеря одного задействованного PV в обоих случаях означает потерю части данных. У raid1 после отказа одного диска остаётся вторая копия.

6. Для продолжения чередования по двум устройствам нужны свободные экстенты на двух разных PV. В gr02 оба исходных PV заняты полностью. Для сохранения схемы нужно добавить два PV либо освободить место на одном из старых и добавить новый.

7. В части 4 LVM изменяет размер блочного устройства, а ext4 поддерживает увеличение во время работы. В части 3 менялась таблица разделов и запускалась проверка e2fsck. Для этой последовательности размонтировал ФС.

8. Классический снапшот хранит прежнее содержимое изменяемых участков. За время опыта объём изменений оказался меньше 1 ГиБ. Если область переполнится без расширения, снимок станет недействительным.

9. Да. Снимок сохранил первые 6 строк, в оригинале появилось ещё 3 строки.

10. При удалении или повреждении файла на уровне ФС изменения попадут на обе копии зеркала. Для возврата к прежней версии нужна отдельная копия данных.

11. Проверяю доступность pvs и наличие строк в его выводе без заголовка. При отсутствии PV вывожу «LVM не используется». Без прав root и рабочего sudo скрипт завершается с кодом 1.

12. mdadm управляет программными RAID-массивами Linux. LVM распределяет место между логическими томами, позволяет изменять их размеры, создавать снапшоты и использовать RAID. Для одного массива можно выбрать mdadm. Для нескольких томов с изменяемыми размерами удобен LVM. Эти средства можно использовать вместе.

## Вывод

Увеличил раздел и файловую систему с сохранением файла. Расширил lv_linear с 3 до 4 ГиБ без размонтирования. После замены диска восстановил зеркало и проверил данные. Сравнил оригинал со снапшотом во время записи. В паспорт v4 добавил сведения о дисках, разделах, ФС и LVM.
