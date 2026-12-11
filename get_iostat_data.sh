#!/bin/bash

# CHANGE LOG
# -----------
# 2021-09-22    njeffrey        script created
# 2022-10-29    njeffrey        add vmstat output
# 2022-11-24    njeffrey        add df output
# 2026-01-19    njeffrey        convert iostat CPU data to CSV format for easy graphing and visualization
# 2026-01-20    njeffrey        add optional gnuplot visualization 
# 2026-02-18    njeffrey        convert iostat disk data to CSV format for easy graphing and visualization
# 2026-02-18    njeffrey        add "top" and "ps -ef" output
# 2026-06-29    njeffrey        add lsblk output
# 2026-12-07    njeffrey        change #!/bin/sh to #!/bin/bash because Ubuntu symlinks /bin/sh to /bin/fish which does not understand [[ ]] 
# 2026-12-08    njeffrey        run iostat with "LC_ALL=C S_TIME_FORMAT=ISO" to ensure we have a consistent datestamp format
# 2026-12-08    njeffrey        add physical memory and paging space monitoring, save as CSV output
# 2026-12-10    njeffrey        refactor iostat CPU and disk into a single section, save as CSV output


# USAGE
# -----
# this script runs once per minute from cron
# * * * * * /root/get_iostat_data.sh >/dev/null 2>&1  #capture iostat perf data

# OUTSTANDING TASKS
# ------------------
# Some Linux distros delete the contents of /tmp/* at every reboot, so this data may disappear, consider moving to /root/ or /var/log/iostat/ or similar
# Add an error check to confirm the script is not already running


# NOTES
# -----
# This script captures iostat data for performance troubleshooting
# Old files are automatically deleted after 30 days
# This script has GNU-isms like "awk -i inline", "df -h", and "sed -i", so will likely not work on BSD, AIX, etc.
# Tested on RHEL10, Ubuntu 24, expected to work on most common Linux distros using GNU coreutils


# declare variables
datestamp=`date +%Y%m%d%H%M`
YEAR=`date +%Y`
MONTH=`date +%m`
DAY=`date +%d`
HOUR=`date +%H`
MINUTE=`date +%M`


# confirm required files exist
if [ ! -f "/usr/bin/iostat" ]; then
   echo ERROR: Cannot find /usr/bin/iostat , Please install sysstat package.
   exit 1
fi
if [ ! -f "/usr/bin/vmstat" ]; then
   echo ERROR: Cannot find /usr/bin/vmstat , Please install procps-ng package.
   exit 1
fi
if [ ! -f "/usr/bin/top" ]; then
   echo ERROR: Cannot find /usr/bin/top , Please install procps-ng package.
   exit 1
fi
if [ ! -f "/usr/bin/ps"  ]; then
   echo ERROR: Cannot find /usr/bin/ps , Please install with appropriate commands for your distro. 
   exit 1
fi
if [ ! -f "/usr/bin/nmon" ]; then
   # nmon is not part of default install, make this a non-fatal error
   echo WARNING: Cannot find /usr/bin/nmon , Please install nmon package.
   sleep 4
fi


# confirm target folder exists
test -d /tmp/iostat || mkdir -p /tmp/iostat
if [ ! -d "/tmp/iostat" ]; then
   echo ERROR: could not create directory /tmp/iostat
   exit 1
fi


# delete files older than 30 days to avoid filling up the filesystem
# Note that this uses the GNU bash -delete parameter, so not portable to AIX or BSD
echo Deleting old files from /tmp/iostat/
find /tmp/iostat -type f -mtime +1    -name 'iostat.[0-9]*.txt'        -delete  #these should already be appended to monthly CSV summary
find /tmp/iostat -type f -mtime +30   -name 'vmstat.[0-9]*.txt'        -delete
find /tmp/iostat -type f -mtime +30   -name 'nmon.*.csv'               -delete
find /tmp/iostat -type f -mtime +30   -name 'df.[0-9]*.txt'            -delete
find /tmp/iostat -type f -mtime +30   -name 'top.[0-9]*.txt'           -delete
find /tmp/iostat -type f -mtime +30   -name 'ps.[0-9]*.txt'            -delete
find /tmp/iostat -type f -mtime +90   -name 'lsblk.*'                  -delete  #only captures once daily, so keep for 90 days
find /tmp/iostat -type f -mtime +365  -name 'iostat.cpu.summary*.csv'  -delete  #keep monthly summary CSV files  for a year
find /tmp/iostat -type f -mtime +365  -name 'iostat.disk.summary*.csv' -delete  #keep monthly summary CSV files  for a year
find /tmp/iostat -type f -mtime +365  -name 'memory.summary*.csv'      -delete  #keep monthly summary CSV files  for a year
find /tmp/iostat -type f -mtime +365  -name 'swap.summary*.csv'        -delete  #keep monthly summary CSV files  for a year
find /tmp/iostat -type f -mtime +365  -name 'iostat.cpu.stacked*.png'  -delete  #keep monthly summary PNG graphs for a year








echo Capturing iostat CPU and disk metrics
# Save a 10-second average of CPU and disk metrics, do some manipulation, then save CPU and disk metrics to separate monthly CSV files
# This makes it easy to open the latest CSV file in a spreadsheet and get a month worth of data in an easy to consume format.
# Note that we use "LC_ALL=C S_TIME_FORMAT=ISO" to get a standardized datestamp format of 2026-12-08T13:21:54-0600
# If we did not use the above local settings, we would get differingg 12-hour vs 24-hour time, 
# as well as datestamps in either MM/DD/YYYY or YYYY-MM-DD
# This gives us consistent timestamps in ISO8601 format
# We use "10 1" to get 10 iterations of one per second worth of metrics, then output a single average value over those 10 seconds.
# get a 10-second average of iostat disk metrics
LC_ALL=C S_TIME_FORMAT=ISO /usr/bin/iostat -t -y -c -d -x -m 10 1 > /tmp/iostat/iostat.$datestamp.txt
#
# At this point, we have a file with contents similar to the following:
#Linux 6.12.0-264.24.1.el10_3.x86_64 (nagios1)   2026-12-08      _x86_64_        (2 CPU)
#
#2026-12-08T15:26:13-0600
#avg-cpu:  %user   %nice %system %iowait  %steal   %idle
#          18.09   31.16   10.05    0.50    0.00   40.20
#
#Device            r/s     rMB/s   rrqm/s  %rrqm r_await rareq-sz     w/s     wMB/s   wrqm/s  %wrqm w_await wareq-sz     d/s     dMB/s   drqm/s  %drqm d_await dareq-sz     f/s f_await  aqu-sz  %util
#dm-0             0.00      0.00     0.00   0.00    0.00     0.00    7.00      0.04     0.00   0.00    2.00     6.29    0.00      0.00     0.00   0.00    0.00     0.00    0.00    0.00    0.01   1.30
#sda              0.00      0.00     0.00   0.00    0.00     0.00    7.00      0.04     0.00   0.00    2.14     6.29    0.00      0.00     0.00   0.00    0.00     0.00    3.00    0.67    0.02   1.30
#sr0              0.00      0.00     0.00   0.00    0.00     0.00    0.00      0.00     0.00   0.00    0.00     0.00    0.00      0.00     0.00   0.00    0.00     0.00    0.00    0.00    0.00   0.00
#
# Now we will perform some cleanup on the text file to convert to CSV format
#
sed -i -e '/^Linux.*$/d'                                          "/tmp/iostat/iostat.$datestamp.txt" #remove header line from file
sed -i -e '/^[[:space:]]*$/d'                                     "/tmp/iostat/iostat.$datestamp.txt" #remove blank lines from file
sed -i -e '/^avg-cpu:.*$/d'                                       "/tmp/iostat/iostat.$datestamp.txt" #remove header line from file
sed -i -E 's/^[[:space:]]+//'                                     "/tmp/iostat/iostat.$datestamp.txt" #remove leading spaces from the line containing CPU metrics
sed -i -e '/^Device.*$/d'                                         "/tmp/iostat/iostat.$datestamp.txt" #remove header line from file
sed -i -e '/^sr[0-9].*$/d'                                        "/tmp/iostat/iostat.$datestamp.txt" #remove line for sr0, we do not care about CD-ROM devices
sed -i -E 's/[[:space:]]+/,/g'                                    "/tmp/iostat/iostat.$datestamp.txt" #change one or more spaces between values to single comma
#
# At this point, the file looks similar to:
#2026-12-08T15:44:12-0600
#18.09,31.16,10.05,0.50,0.00,40.20
#dm-0,0.00,0.00,0.00,0.00,0.00,0.00,8.00,0.05,0.00,0.00,2.75,6.12,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.02,1.30
#sda,0.00,0.00,0.00,0.00,0.00,0.00,8.00,0.05,0.00,0.00,2.88,6.12,0.00,0.00,0.00,0.00,0.00,0.00,3.00,0.67,0.03,1.30
#
# use an awk script to capture the datestamp line and prepend it to each line containing iostat values
# GNU-ism warning, this uses the GNU awk (gawk) in-place editing parameter "-i inplace" , not available in AIX or BSD awk
#
awk -i inplace -F, '/^[0-9]{4}-[0-9]{2}-[0-9]{2}T/ {timestamp=$0; next} NF > 1 && timestamp != "" {print timestamp "," $0}' "/tmp/iostat/iostat.$datestamp.txt"
#
# Now the file contents look similar to the following, but we still need to get rid of that leading line with just a timestamp
#
#2026-12-08T15:44:12-0600
#2026-12-08T15:44:12-0600,18.09,31.16,10.05,0.50,0.00,40.20
#2026-12-08T15:44:12-0600,dm-0,0.00,0.00,0.00,0.00,0.00,0.00,8.00,0.05,0.00,0.00,2.75,6.12,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.02,1.30
#2026-12-08T15:44:12-0600,sda,0.00,0.00,0.00,0.00,0.00,0.00,8.00,0.05,0.00,0.00,2.88,6.12,0.00,0.00,0.00,0.00,0.00,0.00,3.00,0.67,0.03,1.30
#
# delete any lines not containing commas, this will get rid of that line containing only the datestamp
#
sed '/,/!d' "/tmp/iostat/iostat.$datestamp.txt"
#
# At this point, the text file is just the way we want it.  
# In  this example, the first line contains the CPU metrics, while all subsequent lines are disk metrics.
# This makes it easy to parse out using head or tail
#2026-12-08T15:44:12-0600,18.09,31.16,10.05,0.50,0.00,40.20
#2026-12-08T15:44:12-0600,dm-0,0.00,0.00,0.00,0.00,0.00,0.00,8.00,0.05,0.00,0.00,2.75,6.12,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.02,1.30
#2026-12-08T15:44:12-0600,sda,0.00,0.00,0.00,0.00,0.00,0.00,8.00,0.05,0.00,0.00,2.88,6.12,0.00,0.00,0.00,0.00,0.00,0.00,3.00,0.67,0.03,1.30
#
# Confirm that the monthly summary CSV file for CPU already exists, create if required with header row
OUT_CSV="/tmp/iostat/iostat.cpu.summary.$YEAR-$MONTH.csv"
if [[ ! -f "$OUT_CSV" ]]; then
   echo "timestamp,user,nice,system,iowait,steal,idle" > "$OUT_CSV"
fi
# Parse out the CPU metrics and append them to the monthly summary CSV file
# This will be the first line in the file, so we parse out using /bin/head
head -n 1 "/tmp/iostat/iostat.$datestamp.txt" >> "$OUT_CSV"
#
# Confirm that the monthly summary CSV file for disk already exists, create if required with header row
OUT_CSV="/tmp/iostat/iostat.disk.summary.$YEAR-$MONTH.csv"
if [[ ! -f "$OUT_CSV" ]]; then
   echo "Timestamp,Device,r/s,rMB/s,rrqm/s,%rrqm,r_await,rareq-sz,w/s,wMB/s,wrqm/s,%wrqm,w_await,wareq-sz,d/s,dMB/s,drqm/s,%drqm,d_await,dareq-sz,f/s,f_await,aqu-sz,%util" > "$OUT_CSV"
fi
# Parse out the CPU metrics and append them to the monthly summary CSV file
# This will be everything except the first line in the file, so we parse out using /bin/tail -n +2 to start counting at line 2
tail -n +2 "/tmp/iostat/iostat.$datestamp.txt" >> "$OUT_CSV"
#
# At this point, the CPU and disk metrics have been appended to their respective monthly CSV files, so we can delete the per-minute iostat file
test -f "/tmp/iostat/iostat.$datestamp.txt" && rm -f "/tmp/iostat/iostat.$datestamp.txt"



# Once per day, visualize the iostat CPU utilization into a graph, rotate graph monthly
# We run this daily at 23:59, because if we run at 00:00, it might rollover to a new month
# If  is available, visualize the data daily at midnight
# If  is not installed, this entire section will be skipped.
# This will make a graphic image available at /tmp/iostat/iostat.cpu.stacked.$YEAR-$MONTH.png
#
if [[ "$HOUR" == "23" && "$MINUTE" == "59" && -x "/bin/gnuplot" ]]; then
   #
   # creating gnuplot script
   #
   GNUPLOT_SCRIPT=/tmp/iostat/iostat.cpu.gnuplot
   test -f $GNUPLOT_SCRIPT && rm -f $GNUPLOT_SCRIPT 
   test -f $GNUPLOT_SCRIPT && echo ERROR: could not delete old version of $GNUPLOT_SCRIPT && sleep 5
   #
   echo 'set terminal pngcairo size 1400,650'									>> $GNUPLOT_SCRIPT 
   echo "set output \"/tmp/iostat/iostat.cpu.stacked.$YEAR-$MONTH.png\""					>> $GNUPLOT_SCRIPT 	#output filename includes $YEAR-$MONTH timestamp 
   echo ' '	                                                                       				>> $GNUPLOT_SCRIPT
   echo 'set datafile separator ","'										>> $GNUPLOT_SCRIPT 
   echo 'set datafile columnheaders'										>> $GNUPLOT_SCRIPT 
   echo ' '	                                       			                                 	>> $GNUPLOT_SCRIPT
   echo '# x-axis configuration'										>> $GNUPLOT_SCRIPT
   echo '# --------------------'										>> $GNUPLOT_SCRIPT
   echo 'set xdata time'											>> $GNUPLOT_SCRIPT 
   echo 'set timefmt "%Y-%m-%dT%H:%M:%S"'									>> $GNUPLOT_SCRIPT      #this is the format of the timestamps in the CSV file
   echo '#set format x "%H:%M:%S"'										>> $GNUPLOT_SCRIPT 
   echo 'set format x "%Y-%m-%d %H:%M"'										>> $GNUPLOT_SCRIPT      #format that timestamps will display in the graph
   echo 'set xtics rotate by 90 right'										>> $GNUPLOT_SCRIPT      #rotate the x-axis timestamp labels so they are vertical on the graph
   echo '# reduce clutter if many points'									>> $GNUPLOT_SCRIPT 
   echo 'set xtics nomirror'											>> $GNUPLOT_SCRIPT 
   echo 'set xtics out'												>> $GNUPLOT_SCRIPT 
   echo '# prevent x axis labels from overlapping by reducing tick frequency'					>> $GNUPLOT_SCRIPT 
   echo 'set xtics auto'											>> $GNUPLOT_SCRIPT 
   echo '#set xtics 60   # one label every 60 seconds (time axis)'						>> $GNUPLOT_SCRIPT 
   echo ' '	                                                                       			 	>> $GNUPLOT_SCRIPT
   echo '# Graph configuration'											>> $GNUPLOT_SCRIPT
   echo '# -------------------'											>> $GNUPLOT_SCRIPT
   echo 'set xlabel "Time"'											>> $GNUPLOT_SCRIPT
   echo 'set ylabel "CPU %"'											>> $GNUPLOT_SCRIPT
   echo 'set title "CPU Utilization (stacked)"'									>> $GNUPLOT_SCRIPT
   echo 'set yrange [0:100]'											>> $GNUPLOT_SCRIPT      #vertical axis range is CPU% so 0 to 100
   echo ' '	                               			                               			>> $GNUPLOT_SCRIPT
   echo 'set key outside'											>> $GNUPLOT_SCRIPT
   echo 'set style fill solid 1.0 border -1'									>> $GNUPLOT_SCRIPT
   echo ' '	                                       			                                 	>> $GNUPLOT_SCRIPT
   echo '# Styles'												>> $GNUPLOT_SCRIPT
   echo '# ------'												>> $GNUPLOT_SCRIPT
   echo 'set style line 1 lc rgb "#4C72B0" lw 1   # user   (blue)'						>> $GNUPLOT_SCRIPT
   echo 'set style line 2 lc rgb "#ADD8E6" lw 1   # nice   (lightblue)'						>> $GNUPLOT_SCRIPT
   echo 'set style line 3 lc rgb "#800080" lw 1   # system (purple)'						>> $GNUPLOT_SCRIPT
   echo 'set style line 4 lc rgb "#FF0000" lw 1   # iowait (red)'						>> $GNUPLOT_SCRIPT
   echo 'set style line 5 lc rgb "#A52A2A" lw 1   # steal  (brown)'						>> $GNUPLOT_SCRIPT
   echo 'set style line 6 lc rgb "#90EE90" lw 1   # idle   (lightgreen)'					>> $GNUPLOT_SCRIPT
   echo ' '	                                                                       			 	>> $GNUPLOT_SCRIPT
   echo '# Plot stacked CPU utilization'									>> $GNUPLOT_SCRIPT
   echo '# ----------------------------'									>> $GNUPLOT_SCRIPT
   echo 'plot \'												>> $GNUPLOT_SCRIPT
   echo "  \"$OUT_CSV\"  \\"											>> $GNUPLOT_SCRIPT	#input filename is based on a variable, fiddly with escaping " and \
   echo '          using 1:(0):2                                with filledcurves ls 1 title "user", \'		>> $GNUPLOT_SCRIPT      #use filledcurves with explicit lower and upper boundaries so the fills do not overlap
   echo '  ""      using 1:2:($2+$3)                            with filledcurves ls 2 title "nice", \'		>> $GNUPLOT_SCRIPT
   echo '  ""      using 1:($2+$3):($2+$3+$4)                   with filledcurves ls 3 title "system", \'	>> $GNUPLOT_SCRIPT
   echo '  ""      using 1:($2+$3+$4):($2+$3+$4+$5)             with filledcurves ls 4 title "iowait", \'	>> $GNUPLOT_SCRIPT
   echo '  ""      using 1:($2+$3+$4+$5):($2+$3+$4+$5+$6)       with filledcurves ls 5 title "steal", \'	>> $GNUPLOT_SCRIPT
   echo '  ""      using 1:($2+$3+$4+$5+$6):($2+$3+$4+$5+$6+$7) with filledcurves ls 6 title "idle"'		>> $GNUPLOT_SCRIPT
   #
   #
   # Now that we have the gnuplot script, generate a graph
   #
   echo Creating gnuplot diagram of iostat CPU at /tmp/iostat/iostat.cpu.stacked.$YEAR-$MONTH.png
   /bin/gnuplot $GNUPLOT_SCRIPT
fi





# capture vmstat data, because the DBA team wants to see vmstat output, even though it gives the same CPU usage info as iostat
# only capture once every 15 minutes to save disk space
# Use -y parameter to skip first output line showing stats since last reboot
# Use "10 1" to show the average of 10 seconds of data in 1 line of output
if [[ "$MINUTE" =~ ^(00|15|30|45)$ ]] && [[ -x /usr/bin/vmstat ]]; then
   echo Capturing vmstat metrics
   /usr/bin/vmstat -y 10 1 >/tmp/iostat/vmstat.$datestamp.txt
fi


# capture top data to find any big CPU or RAM users
# only capture once every 15 minutes to save disk space
if [[ "$MINUTE" =~ ^(00|15|30|45)$ ]] && [[ -x /usr/bin/top ]]; then
   echo Capturing top metrics
   /usr/bin/top -b -n 1 >/tmp/iostat/top.$datestamp.txt
fi


# capture ps output to show running processes
# only capture once every 15 minutes to save disk space
if [[ "$MINUTE" =~ ^(00|15|30|45)$ ]] && [[ -x /usr/bin/ps ]]; then
   echo Capturing ps metrics
   /usr/bin/ps -ef  >/tmp/iostat/ps.$datestamp.txt
fi


# capture nmon data, because it shows the utilization of each processor core
# the nmon data is quote verbose, so consumes a lot of space, so only capture once every 15 minutes
# Note that the nmon process will background itself automatically, so this section is non-blocking for the rest of the script
if [[ "$MINUTE" =~ ^(01|16|31|46)$ ]] && [[ -x /usr/bin/nmon ]]; then
   echo Capturing nmon metrics
   /usr/bin/nmon -F "/tmp/iostat_nmon_${datestamp}.csv" -s 1 -c 10
fi


# capture filesystem usage hourly
if [[ "$MINUTE" == "00" ]]; then
   /bin/df -h > /tmp/iostat/df.$datestamp.txt
fi



# capture physical memory and paging space usage hourly, save in CSV format
if [[ "$MINUTE" == "37" ]]; then
   /bin/free -m > /tmp/iostat/free.$datestamp.txt
   #
   # Using megabytes seems like a reasonable value, since showing GB in integer values is too broad
   # At this point we have a text file with contents similar to:
   #               total        used        free      shared  buff/cache   available
   #Mem:            3586        1101         160           4        2590        2485
   #Swap:           4095        1138        2957
   #
   # parse out physical memory and swap into separate files
   cat /tmp/iostat/free.$datestamp.txt | grep Mem:  | tr -s " " | sed -e "s/ /,/g" | cut -d , -f 2,3,4,5,6 > /tmp/iostat/memory.$datestamp.txt
   cat /tmp/iostat/free.$datestamp.txt | grep Swap: | tr -s " " | sed -e "s/ /,/g" | cut -d , -f 2,3,4,5,6 > /tmp/iostat/swap.$datestamp.txt
   #
   # insert a timestamp at the beginning of each line
   sed -i -e "s/^/$YEAR-$MONTH-$DAY,$HOUR:$MINUTE,/g" /tmp/iostat/memory.$datestamp.txt
   sed -i -e "s/^/$YEAR-$MONTH-$DAY,$HOUR:$MINUTE,/g" /tmp/iostat/swap.$datestamp.txt
   # 
   # Create monthly CSV file for physical memory if it does not already exist
   OUT_CSV="/tmp/iostat/memory.summary.$YEAR-$MONTH.csv"
   # If the CSV file does not already exist, create the header once
   if [[ ! -f "$OUT_CSV" ]]; then
      echo "date,time,total_MB,used,free,shared,buffcache,available" > "$OUT_CSV"
   fi
   #
   # Create monthly CSV file for swap if it does not already exist
   OUT_CSV="/tmp/iostat/swap.summary.$YEAR-$MONTH.csv"
   # If the CSV file does not already exist, create the header once
   if [[ ! -f "$OUT_CSV" ]]; then
      echo "date,time,total_MB,used,free" > "$OUT_CSV"
   fi
   #
   # Append the physical memory and swap values to their respective monthly CSV files
   OUT_CSV="/tmp/iostat/memory.summary.$YEAR-$MONTH.csv"
   cat /tmp/iostat/memory.$datestamp.txt >> $OUT_CSV
   OUT_CSV="/tmp/iostat/swap.summary.$YEAR-$MONTH.csv"
   cat /tmp/iostat/swap.$datestamp.txt >> $OUT_CSV
   #
   # delete the temporary files after getting everything into the monthly CSV files
   test -f /tmp/iostat/free.$datestamp.txt   && rm -f /tmp/iostat/free.$datestamp.txt 
   test -f /tmp/iostat/memory.$datestamp.txt && rm -f /tmp/iostat/memory.$datestamp.txt 
   test -f /tmp/iostat/swap.$datestamp.txt   && rm -f /tmp/iostat/swap.$datestamp.txt 
fi


# capture lsblk output daily at 01:01am
if [[ "$HOUR" == "01" ]]; then
   if [[ "$MINUTE" == "01" ]]; then
      /bin/lsblk > /tmp/iostat/lsblk.$datestamp
   fi
fi


