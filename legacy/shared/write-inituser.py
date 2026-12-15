# Writes the emergency user (inituser) for a Zope 4 WSGI instance, the same
# `user:{SHA}<base64 sha1>` line that Zope2/utilities/mkwsgiinstance.py writes.
#
# Used by docker-entrypoint-buildout.sh on Plone 5.2 only. Zope 4 ships
# Zope2/utilities/zpasswd.py as a deprecation stub that exits 0 and writes
# nothing, so the entrypoint cannot use it there.
#
# Run as: bin/zopepy write-inituser.py -u <user> -p <password> <file>
import binascii
import hashlib
import os
import sys


def main(argv):
    args = argv[1:]
    user = args[args.index('-u') + 1]
    password = args[args.index('-p') + 1]
    filename = args[-1]
    digest = binascii.b2a_base64(
        hashlib.sha1(password.encode('utf-8')).digest())[:-1]
    with open(filename, 'wb') as fp:
        fp.write(user.encode('utf-8') + b':{SHA}' + digest + b'\n')
    os.chmod(filename, 0o644)
    print('wrote inituser for %s' % user)


if __name__ == '__main__':
    main(sys.argv)
