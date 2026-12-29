import subprocess, sys, os, time, json
os.makedirs(sys.argv[3], exist_ok=True)
d=json.loads(subprocess.check_output(["xcrun","simctl","list","devices","available","-j"]))["devices"]
print({k:[x["name"] for x in v] for k,v in d.items()})
u=[x["udid"] for k,v in d.items() for x in v if x["name"].startswith("iPhone")][-1]
def s(*a): print(a, subprocess.run(["xcrun","simctl",*a]).returncode, flush=True)
s("bootstatus",u,"-b"); s("install",u,sys.argv[1]); s("launch",u,"io.github.johannwzk.skitogether")
time.sleep(40); s("io",u,"screenshot",sys.argv[3]+"/first.png")
